#!/usr/bin/env python3
"""音频渲染：乐谱 → MIDI（scoreproof 校验转换）→ WAV（tinysoundfont）→ MP3（lameenc）。

全部在 Python 进程内完成，不调用任何外部命令行程序：
  * WAV：tinysoundfont 加载技能目录内的 GM 音色库，按 MIDI 事件时间渲染；
  * MP3：lameenc 直接编码 PCM；lameenc 不可用时回退到 pydub + ffmpeg
    （ffmpeg 优先用 imageio-ffmpeg 自带的二进制，其次才是系统 PATH）。

用法：
  python3 scripts/render_audio.py --input out/tune.repaired.musicxml --out-dir out --name tune
"""
from __future__ import annotations

import argparse
import shutil
import sys
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from msp_common import (  # noqa: E402
    DEFAULT_OUT_DIR,
    ensure_music_dir,
    ensure_runtime,
    find_soundfont,
    human_size,
    load_pydub,
    patch_pydub_converters,
    relativize_paths,
    slugify,
    write_json,
)

WAV_CHUNK = 1024

from manifest_audio import resolve_audio_config  # noqa: E402


def add_audio_args(parser: argparse.ArgumentParser) -> None:
    group = parser.add_argument_group("音频渲染")
    group.add_argument("--manifest", help="项目 manifest.json 路径；读取 audio 显式配置或按 artStyle/genre 推断音色库")
    group.add_argument("--soundfont", help="GM 音色库路径/裸文件名（默认技能目录 assets/soundfonts/basic/GeneralUser-GS.sf2，也可用 MSP_SOUNDFONT）")
    group.add_argument("--sample-rate", type=int, default=44100, help="采样率（默认 44100）")
    group.add_argument("--gain", type=float, default=0.6, help="合成器增益（默认 0.6）")
    group.add_argument(
        "--normalize-to",
        type=float,
        default=0.0,
        help="把 WAV 峰值归一化到指定值（0~1，如 0.89；默认 0 不归一化）。用于不同音色库/多曲之间响度一致",
    )
    group.add_argument("--bitrate", default="192k", help="MP3 码率（默认 192k）")
    group.add_argument("--fade-out-ms", type=int, default=0, help="结尾淡出毫秒数（默认 0，不淡出）")
    group.add_argument("--tail-seconds", type=float, default=0.0, help="最后一个音符之后额外渲染的尾音秒数（默认 0，便于 BGM 无缝循环；需要释音衰减时设为 1~2）")
    group.add_argument(
        "--mp3-encoder",
        choices=("auto", "lameenc", "ffmpeg"),
        default="auto",
        help="MP3 编码器：auto 优先 lameenc，失败回退 ffmpeg（默认 auto）",
    )


def _to_midi(source: Path, midi_path: Path) -> dict:
    """优先用 scoreproof 做带校验的转换；输入已是 MIDI 时直接复制。"""
    if source.suffix.lower() in (".mid", ".midi"):
        shutil.copyfile(source, midi_path)
        return {"source_format": "midi", "target_format": "midi", "confidence": "exact", "copied": True}

    import scoreproof

    if midi_path.exists():
        midi_path.unlink()
    result = scoreproof.convert(str(source), str(midi_path))
    return result.to_dict()


def render_wav(
    midi_path: Path,
    wav_path: Path,
    soundfont: Path,
    sample_rate: int = 44100,
    gain: float = 0.6,
    tail_seconds: float = 0.0,
    normalize_to: float = 0.0,
) -> dict:
    """用 tinysoundfont 在进程内把 MIDI 渲染成 16-bit 立体声 WAV。"""
    import numpy as np
    import tinysoundfont as ts

    synth = ts.Synth(gain=gain, samplerate=sample_rate)
    synth.sfload(str(soundfont))
    sequencer = ts.Sequencer(synth)

    events = ts.midi.load(str(midi_path))
    last_event = max((event.t for event in events), default=0.0)
    sequencer.add(events)

    # 事件全部发出后再渲染一段尾音，让释音自然衰减；上限防止异常 MIDI 死循环
    limit = int((last_event + max(tail_seconds, 0.0) + 5.0) * sample_rate)
    chunks: list = []
    produced = 0
    while not sequencer.is_empty() and produced < limit:
        buf = synth.generate(WAV_CHUNK)
        chunks.append(np.frombuffer(buf, dtype=np.float32).copy())
        produced += WAV_CHUNK

    tail_samples = int(max(tail_seconds, 0.0) * sample_rate)
    while tail_samples > 0:
        size = min(WAV_CHUNK, tail_samples)
        chunks.append(np.frombuffer(synth.generate(size), dtype=np.float32).copy())
        tail_samples -= size

    if not chunks:
        raise RuntimeError(f"tinysoundfont 没有产出音频：{midi_path}")

    data = np.concatenate(chunks).reshape(-1, 2)
    peak_before = float(np.max(np.abs(data))) if data.size else 0.0
    # 峰值归一化：不同音色库/不同曲目的原始响度差异很大（实测 0.06~0.47），
    # 统一归一化到同一峰值可避免游戏里各关卡 BGM 忽大忽小。
    if normalize_to > 0 and peak_before > 1e-8:
        data = data * (normalize_to / peak_before)
    peak = float(np.max(np.abs(data))) if data.size else 0.0
    pcm = (np.clip(data, -1.0, 1.0) * 32767.0).astype("<i2")

    if wav_path.exists():
        wav_path.unlink()
    with wave.open(str(wav_path), "wb") as fh:
        fh.setnchannels(2)
        fh.setsampwidth(2)
        fh.setframerate(sample_rate)
        fh.writeframes(pcm.tobytes())

    if not wav_path.exists() or wav_path.stat().st_size == 0:
        raise RuntimeError(f"WAV 写出失败（文件缺失或为空）：{wav_path}")

    return {
        "engine": "tinysoundfont",
        "events": len(events),
        "last_event_s": round(last_event, 3),
        "seconds": round(len(data) / sample_rate, 3),
        "peak": round(peak, 4),
        "peak_before": round(peak_before, 4),
        "normalize_to": round(normalize_to, 4) if normalize_to > 0 else None,
    }


def _bitrate_kbps(bitrate: str) -> int:
    text = str(bitrate).strip().lower().rstrip("k")
    try:
        return max(32, int(float(text)))
    except ValueError:
        return 192


def export_mp3(segment, mp3_path: Path, bitrate: str = "192k", encoder: str = "auto") -> dict:
    """把 pydub 音频段编码成 MP3；任何路径都要求产出非空文件。"""
    if mp3_path.exists():
        mp3_path.unlink()

    failures: list[str] = []

    if encoder in ("auto", "lameenc"):
        try:
            import lameenc

            seg = segment if segment.sample_width == 2 else segment.set_sample_width(2)
            enc = lameenc.Encoder()
            enc.set_bit_rate(_bitrate_kbps(bitrate))
            enc.set_in_sample_rate(seg.frame_rate)
            enc.set_channels(seg.channels)
            enc.set_quality(2)
            mp3_path.write_bytes(enc.encode(seg.raw_data) + enc.flush())
            if mp3_path.stat().st_size > 0:
                return {"encoder": "lameenc", "ffmpeg": None, "ffprobe": None}
            failures.append("lameenc 产出的 MP3 为空")
        except Exception as exc:  # noqa: BLE001 - auto 模式下继续尝试 ffmpeg
            failures.append(f"lameenc：{exc}")
            if encoder == "lameenc":
                raise RuntimeError(f"MP3 编码失败（{'; '.join(failures)}）") from exc

    if encoder in ("auto", "ffmpeg"):
        ffmpeg, ffprobe = patch_pydub_converters()
        if ffmpeg is None:
            failures.append("找不到可用的 ffmpeg（可 pip install imageio-ffmpeg，或设置 MSP_FFMPEG）")
        else:
            try:
                segment.export(mp3_path, format="mp3", bitrate=bitrate)
                if mp3_path.stat().st_size > 0:
                    return {"encoder": "pydub+ffmpeg", "ffmpeg": ffmpeg, "ffprobe": ffprobe}
                failures.append("pydub+ffmpeg 产出的 MP3 为空")
            except Exception as exc:  # noqa: BLE001
                failures.append(f"pydub+ffmpeg：{exc}")

    raise RuntimeError(f"MP3 编码失败：{'; '.join(failures) or '没有可用编码器'}")


def render_audio(
    source: Path,
    out_dir: Path,
    slug: str,
    soundfont: str | None = None,
    sample_rate: int = 44100,
    gain: float = 0.6,
    bitrate: str = "192k",
    fade_out_ms: int = 0,
    tail_seconds: float = 0.0,
    normalize_to: float = 0.0,
    mp3_encoder: str = "auto",
    manifest: str | None = None,
) -> dict:
    source = Path(source).expanduser().resolve()
    if not source.exists():
        raise SystemExit(f"找不到输入乐谱：{source}")

    # 音色库 / 归一化：CLI 显式 > manifest 显式 > manifest 标签推断 > 环境变量 > 技能默认
    cfg = resolve_audio_config(manifest, soundfont, normalize_to if normalize_to > 0 else None)
    soundfont = cfg["soundfont"]
    normalize_to = cfg["normalize_to"]

    midi_path = out_dir / f"{slug}.mid"
    midi_info = _to_midi(source, midi_path)

    font = find_soundfont(soundfont)
    if font is None:
        raise SystemExit(
            "未找到 GM 音色库，无法渲染 WAV。\n"
            "  修复：python3 scripts/setup_env.py   （会把音色库下载到技能目录 assets/soundfonts/basic/）\n"
            "  或：export MSP_SOUNDFONT=/path/to/your.sf2"
        )

    wav_path = out_dir / f"{slug}.wav"
    wav_info = render_wav(
        midi_path, wav_path, font,
        sample_rate=sample_rate, gain=gain, tail_seconds=tail_seconds,
        normalize_to=normalize_to,
    )

    AudioSegment = load_pydub()

    segment = AudioSegment.from_wav(wav_path)
    if fade_out_ms > 0:
        segment = segment.fade_out(min(fade_out_ms, len(segment)))
    mp3_path = out_dir / f"{slug}.mp3"
    mp3_info = export_mp3(segment, mp3_path, bitrate=bitrate, encoder=mp3_encoder)

    info = {
        "source": str(source),
        "midi": {"path": str(midi_path), "bytes": midi_path.stat().st_size, "conversion": midi_info},
        "wav": {"path": str(wav_path), "bytes": wav_path.stat().st_size, **wav_info},
        "mp3": {"path": str(mp3_path), "bytes": mp3_path.stat().st_size, "bitrate": bitrate, **mp3_info},
        "audio": {
            "duration_ms": len(segment),
            "duration_s": round(len(segment) / 1000, 3),
            "channels": segment.channels,
            "frame_rate": segment.frame_rate,
            "sample_width": segment.sample_width,
        },
        "engine": {
            "wav_engine": wav_info["engine"],
            "mp3_encoder": mp3_info["encoder"],
            "soundfont": str(font),
            "soundfont_source": cfg["soundfont_source"],
            "soundfont_reason": cfg["soundfont_reason"],
            "manifest": cfg.get("manifest"),
            "sample_rate": sample_rate,
            "gain": gain,
            "tail_seconds": tail_seconds,
            "normalize_to": normalize_to if normalize_to > 0 else None,
            "normalize_source": cfg["normalize_source"],
            "normalize_reason": cfg["normalize_reason"],
            "ffmpeg": mp3_info.get("ffmpeg"),
        },
    }
    if cfg.get("notes"):
        info["notes"] = cfg["notes"]
    # 落盘用相对路径；返回值保留绝对路径供 pipeline 汇总
    write_json(out_dir / f"{slug}.audio.json", relativize_paths(info, out_dir))
    return info


def audio_markdown(info: dict) -> list[str]:
    audio = info["audio"]
    engine = info["engine"]
    return [
        "## 音频",
        "",
        f"- MIDI：`{info['midi']['path']}`（{human_size(info['midi']['bytes'])}，"
        f"转换置信度 {info['midi']['conversion'].get('confidence', '-')}）",
        f"- WAV：`{info['wav']['path']}`（{human_size(info['wav']['bytes'])}，{engine['wav_engine']} 渲染）",
        f"- MP3：`{info['mp3']['path']}`（{human_size(info['mp3']['bytes'])}，码率 {info['mp3']['bitrate']}，"
        f"{engine['mp3_encoder']} 编码）",
        f"- 时长 {audio['duration_s']} 秒，{audio['channels']} 声道，{audio['frame_rate']} Hz",
        f"- 音色库：`{engine['soundfont']}`（来源：{engine['soundfont_source']}，{engine['soundfont_reason']}）",
        f"- 峰值：{info['wav'].get('peak')}（归一化前 {info['wav'].get('peak_before')}，"
        f"目标 {engine.get('normalize_to') or '未启用'}，来源：{engine['normalize_source']}）",
        *([f"- 提示：{n}" for n in info.get("notes", [])]),
        "",
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description="乐谱 → MIDI → WAV → MP3（纯 Python 库实现）")
    parser.add_argument("--input", required=True, help="输入乐谱或 MIDI")
    add_audio_args(parser)
    parser.add_argument(
        "--out-dir",
        default=DEFAULT_OUT_DIR,
        help=f"输出根目录（默认 ./{DEFAULT_OUT_DIR}）；每首音乐会在其下建一个以音乐名为名的子目录",
    )
    parser.add_argument("--name", help="输出文件名（不含扩展名）")
    parser.add_argument("--json", action="store_true", help="输出 JSON")
    args = parser.parse_args()

    ensure_runtime()
    slug = slugify(args.name or Path(args.input).stem)
    out_dir = ensure_music_dir(args.out_dir, slug)

    info = render_audio(
        Path(args.input),
        out_dir,
        slug,
        soundfont=args.soundfont,
        sample_rate=args.sample_rate,
        gain=args.gain,
        bitrate=args.bitrate,
        fade_out_ms=args.fade_out_ms,
        tail_seconds=args.tail_seconds,
        normalize_to=args.normalize_to,
        mp3_encoder=args.mp3_encoder,
        manifest=args.manifest,
    )

    if args.json:
        import json

        print(json.dumps(info, ensure_ascii=False, indent=2))
    else:
        print(f"MIDI：{info['midi']['path']}")
        print(f"WAV ：{info['wav']['path']}（{info['audio']['duration_s']} 秒，{info['engine']['wav_engine']}）")
        print(
            f"MP3 ：{info['mp3']['path']}（{human_size(info['mp3']['bytes'])}，"
            f"{info['engine']['mp3_encoder']}）"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
