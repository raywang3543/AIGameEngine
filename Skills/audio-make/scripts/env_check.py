#!/usr/bin/env python3
"""环境自检：逐项确认管线每个环节的依赖是否真的可用。

本技能只依赖 Python 解释器与 pip 包：WAV 用 tinysoundfont、MP3 用 lameenc，
都不需要 fluidsynth / ffmpeg 等命令行程序；ffmpeg 仅作 MP3 的回退项。

用法：
  python3 scripts/env_check.py            # 快速检查（本地依赖）
  python3 scripts/env_check.py --full     # 额外检查 music21 曲库与 thesession.org 连通性
  python3 scripts/env_check.py --json     # 机器可读输出
"""
from __future__ import annotations

import argparse
import sys
import warnings
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from msp_common import (  # noqa: E402
    MIN_PYTHON,
    REQUIRED_MODULES,
    SOUNDFONT_DIR,
    ensure_runtime,
    find_ffmpeg,
    find_soundfont,
    log,
)

SESSION_PROBE = "https://thesession.org/tunes/1?format=json"


def check_python() -> dict:
    ok = sys.version_info >= MIN_PYTHON
    return {
        "name": "python",
        "ok": ok,
        "blocking": True,
        "detail": f"{sys.version.split()[0]}（需要 >= {MIN_PYTHON[0]}.{MIN_PYTHON[1]}）",
        "fix": "python3 scripts/setup_env.py",
    }


def check_modules() -> dict:
    versions, missing = {}, []
    with warnings.catch_warnings():
        # pydub 在没有 ffmpeg 时会告警；本管线用 lameenc 编码 MP3，不需要 ffmpeg
        warnings.filterwarnings("ignore", message="Couldn't find ffmpeg", category=RuntimeWarning)
        for name in REQUIRED_MODULES:
            try:
                __import__(name)
                # 优先用发行版元数据：scoreproof 的模块 __version__ 落后于 PyPI 版本号
                versions[name] = _dist_version(name)
            except Exception as exc:  # noqa: BLE001
                missing.append(f"{name}（{exc}）")
    return {
        "name": "python-modules",
        "ok": not missing,
        "blocking": True,
        "detail": ", ".join(f"{k}={v}" for k, v in versions.items()) if versions else "全部缺失",
        "missing": missing,
        "fix": "python3 scripts/setup_env.py",
    }


def _dist_version(name: str) -> str:
    try:
        from importlib.metadata import version

        return version(name)
    except Exception:  # noqa: BLE001
        return "?"


def check_wav_engine() -> dict:
    try:
        import tinysoundfont  # noqa: F401

        return {
            "name": "wav-engine",
            "ok": True,
            "blocking": True,
            "detail": f"tinysoundfont {_dist_version('tinysoundfont')}（进程内渲染，无需 fluidsynth）",
        }
    except Exception as exc:  # noqa: BLE001
        return {
            "name": "wav-engine",
            "ok": False,
            "blocking": True,
            "detail": f"tinysoundfont 不可用：{exc}",
            "fix": "python3 scripts/setup_env.py",
        }


def check_soundfont() -> dict:
    path = find_soundfont()
    if not path:
        return {
            "name": "soundfont",
            "ok": False,
            "blocking": True,
            "detail": f"未找到 GM 音色库（.sf2/.sf3）；默认库位置：{SOUNDFONT_DIR}/basic/GeneralUser-GS.sf2，进阶库在 .../advanced",
            "fix": "python3 scripts/setup_env.py  或设置 MSP_SOUNDFONT=/path/to.sf2",
        }
    size_mb = path.stat().st_size / 1e6
    try:
        local = path.resolve().is_relative_to(SOUNDFONT_DIR.resolve())
    except AttributeError:  # pragma: no cover - Python < 3.9
        local = str(path.resolve()).startswith(str(SOUNDFONT_DIR.resolve()))
    note = "（技能目录内）" if local else "（技能目录外，建议改用 setup_env.py 下载到技能目录）"
    return {"name": "soundfont", "ok": True, "blocking": True, "detail": f"{path}（{size_mb:.1f} MB）{note}"}


def check_mp3_encoder() -> dict:
    try:
        import lameenc  # noqa: F401

        return {
            "name": "mp3-encoder",
            "ok": True,
            "blocking": True,
            "detail": f"lameenc {_dist_version('lameenc')}（进程内编码，无需 ffmpeg）",
        }
    except Exception as exc:  # noqa: BLE001
        lame_error = str(exc)

    ffmpeg = find_ffmpeg()
    if ffmpeg:
        return {
            "name": "mp3-encoder",
            "ok": True,
            "blocking": True,
            "detail": f"lameenc 不可用（{lame_error}），回退 pydub + ffmpeg：{ffmpeg}",
        }
    return {
        "name": "mp3-encoder",
        "ok": False,
        "blocking": True,
        "detail": f"lameenc 不可用（{lame_error}），且没有可用的 ffmpeg",
        "fix": "python3 scripts/setup_env.py  或设置 MSP_FFMPEG=/path/to/ffmpeg",
    }


def check_ffmpeg() -> dict:
    """ffmpeg 只在 lameenc 缺失时用于 MP3 回退，因此是非阻塞项。"""
    path = find_ffmpeg()
    if not path:
        return {
            "name": "ffmpeg",
            "ok": False,
            "blocking": False,
            "detail": "未找到 ffmpeg（lameenc 可用时不需要；仅作 MP3 回退）",
            "fix": "pip install imageio-ffmpeg  或设置 MSP_FFMPEG=/path/to/ffmpeg",
        }
    return {"name": "ffmpeg", "ok": True, "blocking": False, "detail": f"{path}（仅 MP3 回退使用）"}


def check_corpus() -> dict:
    try:
        from music21 import corpus

        bundle = corpus.search("bach")
        return {
            "name": "music21-corpus",
            "ok": len(bundle) > 0,
            "blocking": False,
            "detail": f"music21 内置曲库可检索（'bach' 命中 {len(bundle)} 条）",
        }
    except Exception as exc:  # noqa: BLE001
        return {
            "name": "music21-corpus",
            "ok": False,
            "blocking": False,
            "detail": f"检索失败：{exc}",
            "fix": "首次使用需联网下载 music21 曲库索引；检查网络后重试",
        }


def check_session() -> dict:
    try:
        import requests

        resp = requests.get(
            SESSION_PROBE,
            headers={"User-Agent": "audio-make/1.0"},
            timeout=15,
        )
        ok = resp.status_code == 200 and "settings" in resp.text
        return {
            "name": "thesession-api",
            "ok": ok,
            "blocking": False,
            "detail": f"HTTP {resp.status_code}，{'返回 settings 字段' if ok else '响应异常'}",
        }
    except Exception as exc:  # noqa: BLE001
        return {
            "name": "thesession-api",
            "ok": False,
            "blocking": False,
            "detail": f"无法访问：{exc}",
            "fix": "检查网络；仅影响 thesession.org 检索，music21 曲库与本地文件不受影响",
        }


def main() -> int:
    parser = argparse.ArgumentParser(description="检查乐谱管线依赖")
    parser.add_argument("--full", action="store_true", help="额外检查曲库与网络连通性")
    parser.add_argument("--json", action="store_true", help="输出 JSON")
    args = parser.parse_args()

    ensure_runtime()

    checks = [check_python(), check_modules(), check_wav_engine(), check_soundfont(), check_mp3_encoder(), check_ffmpeg()]
    if args.full:
        checks += [check_corpus(), check_session()]

    blocking_failed = [c for c in checks if c["blocking"] and not c["ok"]]
    warnings = [c for c in checks if not c["blocking"] and not c["ok"]]

    if args.json:
        import json

        print(json.dumps({"checks": checks, "ready": not blocking_failed}, ensure_ascii=False, indent=2))
    else:
        for c in checks:
            mark = "OK  " if c["ok"] else ("FAIL" if c["blocking"] else "WARN")
            print(f"[{mark}] {c['name']:<16} {c['detail']}")
            if not c["ok"] and c.get("fix"):
                print(f"        修复：{c['fix']}")
        print()
        if blocking_failed:
            print(f"未就绪：{len(blocking_failed)} 项阻塞性问题（见上）")
        elif warnings:
            print(f"就绪，但有 {len(warnings)} 项非阻塞警告")
        else:
            print("全部就绪")

    if blocking_failed:
        log("环境未就绪，后续步骤会失败")
    return 1 if blocking_failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
