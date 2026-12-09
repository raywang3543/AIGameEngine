#!/usr/bin/env python3
"""从项目 manifest.json 推断音频配置（音色库 + 响度归一化）。

优先级（高 → 低）：
  1. 命令行 --soundfont / --normalize-to
  2. manifest 显式字段 audio.soundfont / audio.normalizeTo
  3. manifest 标签映射（artStyle 优先于 genre）
  4. 环境变量 MSP_SOUNDFONT / 技能默认库（由 msp_common.find_soundfont 兜底）

标签映射只覆盖技能目录 assets/soundfonts/advanced/ 或 basic/ 中已存在的音色库；
查不到时返回 None，由 find_soundfont 回退到默认库，并在报告里记录来源，不会静默误配。
"""
from __future__ import annotations

import json
import os
from pathlib import Path

from msp_common import SOUNDFONT_SEARCH_DIRS

# 画风比玩法类型更直接决定音色，因此 artStyle 优先匹配
ARTSTYLE_SOUNDFONTS = {
    "pixel": "TimGM6mb.sf2",
    "retro": "TimGM6mb.sf2",
    "8bit": "TimGM6mb.sf2",
    "16bit": "TimGM6mb.sf2",
    "chiptune": "TimGM6mb.sf2",
    "anime": "SGM_V2_01.sf2",
    "cartoon": "GeneralUser-GS.sf2",
    "lowpoly": "GeneralUser-GS.sf2",
    "realistic": "GeneralUser-GS.sf2",
}

GENRE_SOUNDFONTS = {
    "rpg": "SGM_V2_01.sf2",
    "jrpg": "SGM_V2_01.sf2",
    "visual_novel": "SGM_V2_01.sf2",
    "action": "Arachno SoundFont - Version 1.0.sf2",
    "shooter": "Arachno SoundFont - Version 1.0.sf2",
    "fighting": "Arachno SoundFont - Version 1.0.sf2",
    "racing": "Arachno SoundFont - Version 1.0.sf2",
    "casual": "GeneralUser-GS.sf2",
    "puzzle": "GeneralUser-GS.sf2",
    "strategy": "GeneralUser-GS.sf2",
    "simulation": "GeneralUser-GS.sf2",
    "adventure": "GeneralUser-GS.sf2",
    "horror": "GeneralUser-GS.sf2",
}

DEFAULT_NORMALIZE_TO = 0.89


def _resolve_soundfont(value: str, manifest_path: Path) -> Path | None:
    """把 manifest 中的音色库值解析为实际存在的路径，找不到返回 None。

    接受：绝对路径、相对路径、技能音色库目录下的文件名（可省略扩展名）、
    以及相对 manifest 所在目录的路径。
    """
    raw = value.strip()
    if not raw:
        return None
    path = Path(raw).expanduser()
    if path.is_absolute():
        return path if path.is_file() else None

    # 音色库目录按进阶版、基础版顺序查找；进阶版无匹配时自然落到基础版
    bases = (*SOUNDFONT_SEARCH_DIRS, manifest_path.parent, Path.cwd())
    for base in bases:
        candidate = (base / path).resolve()
        if candidate.is_file():
            return candidate
    if not path.suffix:
        for base in bases:
            for suffix in (".sf2", ".sf3"):
                candidate = (base / (path.name + suffix)).resolve()
                if candidate.is_file():
                    return candidate
    return None


def load_manifest_audio(manifest_path: str | Path) -> dict:
    """读取 manifest.json，返回显式配置与标签推断结果（不做优先级合并）。"""
    path = Path(manifest_path).expanduser().resolve()
    if not path.is_file():
        raise SystemExit(f"找不到 manifest 文件：{path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise SystemExit(f"manifest 不是有效 JSON：{path}（{exc}）")
    if not isinstance(data, dict):
        raise SystemExit(f"manifest 顶层必须是对象：{path}")

    audio = data.get("audio")
    if not isinstance(audio, dict):
        audio = {}

    result = {
        "path": str(path),
        "explicit_soundfont": None,
        "explicit_soundfont_raw": None,
        "explicit_normalize_to": None,
        "tag_soundfont": None,
        "tag_normalize_to": None,
        "tag_reason": "无匹配标签",
    }

    raw_font = audio.get("soundfont")
    if isinstance(raw_font, str) and raw_font.strip():
        result["explicit_soundfont_raw"] = raw_font.strip()
        result["explicit_soundfont"] = _resolve_soundfont(raw_font, path)
    raw_norm = audio.get("normalizeTo", audio.get("normalize_to"))
    if isinstance(raw_norm, (int, float)) and not isinstance(raw_norm, bool) and 0 < raw_norm <= 1:
        result["explicit_normalize_to"] = float(raw_norm)

    style = str(data.get("artStyle") or data.get("artStyleSelection") or "").strip().lower()
    genre = str(data.get("genre") or "").strip().lower()
    font_name = None
    reason_parts = []
    if style in ARTSTYLE_SOUNDFONTS:
        font_name = ARTSTYLE_SOUNDFONTS[style]
        reason_parts.append(f"artStyle={style}")
    if font_name is None and genre in GENRE_SOUNDFONTS:
        font_name = GENRE_SOUNDFONTS[genre]
        reason_parts.append(f"genre={genre}")
    if font_name:
        result["tag_soundfont"] = _resolve_soundfont(font_name, path)
        result["tag_normalize_to"] = DEFAULT_NORMALIZE_TO
        result["tag_reason"] = "、".join(reason_parts) + f" → {font_name}"
    return result


def resolve_audio_config(
    manifest_path: str | Path | None,
    cli_soundfont: str | None,
    cli_normalize_to: float | None,
) -> dict:
    """按优先级合并 CLI、manifest 与环境变量，返回最终配置及来源说明。"""
    cfg = {
        "soundfont": cli_soundfont,
        "soundfont_source": "cli" if cli_soundfont else None,
        "soundfont_reason": "命令行 --soundfont 显式指定" if cli_soundfont else None,
        "normalize_to": float(cli_normalize_to) if cli_normalize_to is not None else 0.0,
        "normalize_source": "cli" if cli_normalize_to is not None else None,
        "normalize_reason": "命令行 --normalize-to 显式指定" if cli_normalize_to is not None else None,
        "notes": [],
    }

    if manifest_path:
        manifest = load_manifest_audio(manifest_path)
        cfg["manifest"] = manifest["path"]
        if manifest["explicit_soundfont_raw"] and manifest["explicit_soundfont"] is None:
            cfg["notes"].append(
                f"manifest audio.soundfont 指向的文件不存在：{manifest['explicit_soundfont_raw']}，已忽略"
            )
        if not cfg["soundfont"]:
            if manifest["explicit_soundfont"]:
                cfg["soundfont"] = str(manifest["explicit_soundfont"])
                cfg["soundfont_source"] = "manifest_explicit"
                cfg["soundfont_reason"] = "manifest audio.soundfont 显式指定"
            elif manifest["tag_soundfont"]:
                cfg["soundfont"] = str(manifest["tag_soundfont"])
                cfg["soundfont_source"] = "manifest_tag"
                cfg["soundfont_reason"] = manifest["tag_reason"]
        if cfg["normalize_source"] is None:
            if manifest["explicit_normalize_to"] is not None:
                cfg["normalize_to"] = manifest["explicit_normalize_to"]
                cfg["normalize_source"] = "manifest_explicit"
                cfg["normalize_reason"] = "manifest audio.normalizeTo 显式指定"
            elif manifest["tag_normalize_to"] is not None:
                cfg["normalize_to"] = manifest["tag_normalize_to"]
                cfg["normalize_source"] = "manifest_tag"
                cfg["normalize_reason"] = f"标签推断默认 {manifest['tag_normalize_to']}"

    if not cfg["soundfont"]:
        if os.environ.get("MSP_SOUNDFONT"):
            cfg["soundfont_source"] = "env"
            cfg["soundfont_reason"] = "环境变量 MSP_SOUNDFONT"
        else:
            cfg["soundfont_source"] = "default"
            cfg["soundfont_reason"] = "技能默认音色库"
    if cfg["normalize_source"] is None:
        cfg["normalize_source"] = "default"
        cfg["normalize_reason"] = "未启用归一化"
    return cfg
