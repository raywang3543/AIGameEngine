#!/usr/bin/env python3
"""scoreproof 修复 + 校验报告 + SVG 五线谱导出。

用法：
  python3 scripts/repair_render.py --input tune.abc --out-dir out --name my-tune --png
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from msp_common import (  # noqa: E402
    DEFAULT_OUT_DIR,
    ensure_music_dir,
    ensure_runtime,
    human_size,
    log,
    music21_version,
    now_iso,
    relativize_paths,
    run_scoreproof_json,
    scoreproof_version,
    slugify,
    write_json,
)

SVG_MARKERS = ("<svg", "<path", "<g")


def add_repair_args(parser: argparse.ArgumentParser) -> None:
    group = parser.add_argument_group("修复与出谱（scoreproof）")
    group.add_argument("--page-size", choices=["a4", "letter"], default="a4", help="谱面尺寸（默认 a4）")
    group.add_argument("--png", action="store_true", help="额外导出 PNG 预览（便于快速目视检查）")


def _convert_to_musicxml(source: Path, destination: Path) -> dict:
    """用 scoreproof 的 Python API 转成 MusicXML，同时拿到逐音符校验结果。"""
    import scoreproof

    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        destination.unlink()  # 明确给出输出路径，但仍先清掉旧文件避免歧义
    result = scoreproof.convert(str(source), str(destination))
    return result.to_dict()


def _render(source: Path, target: Path, fmt: str, page_size: str) -> dict:
    if target.exists():
        target.unlink()
    payload = run_scoreproof_json(
        ["render", str(source), "--to", fmt, "--page-size", page_size, "-o", str(target)]
    )
    files = [Path(f) for f in payload.get("files", [])]
    files = [f if f.is_absolute() else (target.parent / f) for f in files]
    files = [f for f in files if f.exists()]
    if not files and target.exists():
        files = [target]
    return {"pages": payload.get("pages", len(files)), "files": files}


def _svg_is_real(path: Path) -> bool:
    try:
        head = path.read_text(encoding="utf-8", errors="ignore")[:4000]
    except OSError:
        return False
    return all(marker in head for marker in SVG_MARKERS[:1]) and any(m in head for m in SVG_MARKERS[1:])


def repair_and_render(
    source: Path,
    out_dir: Path,
    slug: str,
    page_size: str = "a4",
    want_png: bool = False,
) -> dict:
    source = Path(source).expanduser().resolve()
    if not source.exists():
        raise SystemExit(f"找不到输入乐谱：{source}")

    repaired = out_dir / f"{slug}.repaired.musicxml"
    validate = run_scoreproof_json(["validate", str(source)])
    repair = _convert_to_musicxml(source, repaired)
    # 修复后再校验一次，确认问题确实减少而不是被转换掩盖
    validate_after = run_scoreproof_json(["validate", str(repaired)])

    svg_target = out_dir / f"{slug}.svg"
    svg = _render(repaired, svg_target, "svg", page_size)
    svg_files = svg["files"]
    svg_info = {
        "pages": svg["pages"],
        "files": [str(f) for f in svg_files],
        "sizes": [f.stat().st_size for f in svg_files],
        "valid": all(_svg_is_real(f) for f in svg_files) and bool(svg_files),
    }
    if not svg_info["valid"]:
        raise RuntimeError(f"SVG 导出结果异常（未检测到有效谱面内容）：{svg_target}")

    png_info = None
    if want_png:
        png = _render(repaired, out_dir / f"{slug}.png", "png", page_size)
        png_info = {
            "pages": png["pages"],
            "files": [str(f) for f in png["files"]],
            "sizes": [f.stat().st_size for f in png["files"]],
        }

    report = {
        "generated_at": now_iso(),
        "tools": {"scoreproof": scoreproof_version(), "music21": music21_version()},
        "input": {"path": str(source), "format": source.suffix.lstrip(".").lower()},
        "repaired_score": str(repaired),
        "validate": validate,
        "validate_after": validate_after,
        "repair": repair,
        "render": {"page_size": page_size, "svg": svg_info, "png": png_info},
        "summary": {
            "validate_status": validate.get("status"),
            "issues": len(validate.get("issues") or []),
            "issues_after": len(validate_after.get("issues") or []),
            "fix_rules": len(repair.get("fixes") or []),
            "confidence": repair.get("confidence"),
            "note_recall": repair.get("note_recall"),
            "note_precision": repair.get("note_precision"),
            "irregular_bars": len(repair.get("irregular_bars") or []),
            "warnings": len(repair.get("warnings") or []),
        },
    }
    # 落盘的报告用相对路径（相对报告文件所在目录），返回值仍保留绝对路径供调用方使用
    write_json(out_dir / f"{slug}.repair.json", relativize_paths(report, out_dir))
    return report


def _md_table(rows: list[list[str]], header: list[str]) -> list[str]:
    lines = ["| " + " | ".join(header) + " |", "| " + " | ".join("---" for _ in header) + " |"]
    for row in rows:
        lines.append("| " + " | ".join(str(cell) for cell in row) + " |")
    return lines


def repair_markdown(report: dict) -> list[str]:
    validate = report["validate"]
    validate_after = report.get("validate_after") or {}
    repair = report["repair"]
    svg = report["render"]["svg"]
    lines = [
        "## scoreproof 修复与校验",
        "",
        f"- 输入：`{report['input']['path']}`（{report['input']['format']}）",
        f"- 修复后：`{report['repaired_score']}`",
        f"- 修复前校验：{validate.get('status', '未知')}；问题 {len(validate.get('issues') or [])} 项",
        f"- 修复后复检：{validate_after.get('status', '未知')}；问题 {len(validate_after.get('issues') or [])} 项",
        f"- 转换置信度：{repair.get('confidence')}；音符召回 {repair.get('note_recall')}，精确 {repair.get('note_precision')}",
        "",
    ]

    issues = validate.get("issues") or []
    if issues:
        lines += ["### 校验发现的问题", ""]
        lines += _md_table(
            [[i.get("severity", "-"), i.get("check", "-"), i.get("detail", ""), i.get("count", "")] for i in issues],
            ["级别", "检查项", "说明", "次数"],
        )
        lines.append("")

    fixes = repair.get("fixes") or []
    if fixes:
        lines += ["### 已应用的修复规则", ""]
        lines += _md_table(
            [[f.get("rule", "-"), f.get("count", ""), f.get("description", "")] for f in fixes],
            ["规则", "次数", "说明"],
        )
        lines.append("")

    losses = repair.get("expected_losses") or []
    if losses:
        lines += ["### 预期损失", "", "以下内容在目标格式中无法承载，属于格式限制而非错误：", ""]
        lines += [f"- {item}" for item in losses]
        lines.append("")

    irregular = repair.get("irregular_bars") or []
    if irregular:
        lines += ["### 不规则小节", ""]
        lines += [f"- {item}" for item in irregular]
        lines.append("")

    warnings = repair.get("warnings") or []
    if warnings:
        lines += ["### 警告", ""]
        lines += [f"- {item}" for item in warnings]
        lines.append("")

    source, result = repair.get("source") or {}, repair.get("result") or {}
    if source or result:
        lines += ["### 规模对比", ""]
        keys = ["parts", "measures", "notes", "duration", "tempos", "chord_symbols", "lyrics"]
        lines += _md_table([[k, source.get(k, "-"), result.get(k, "-")] for k in keys], ["指标", "源", "结果"])
        lines.append("")

    lines += ["### 五线谱（SVG）", ""]
    for path, size in zip(svg["files"], svg["sizes"]):
        lines.append(f"- `{path}`（{human_size(size)}）")
    lines.append(f"- 页数：{svg['pages']}；谱面内容校验：{'通过' if svg['valid'] else '未通过'}")
    png = report["render"].get("png")
    if png:
        for path, size in zip(png["files"], png["sizes"]):
            lines.append(f"- 预览 `{path}`（{human_size(size)}）")
    lines.append("")
    return lines


def main() -> int:
    parser = argparse.ArgumentParser(description="scoreproof 修复、生成报告并导出 SVG 五线谱")
    parser.add_argument("--input", required=True, help="输入乐谱（.abc / .musicxml / .mxl / .mid）")
    add_repair_args(parser)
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

    report = repair_and_render(Path(args.input), out_dir, slug, args.page_size, args.png)
    md_path = out_dir / f"{slug}.repair.md"
    md_path.write_text(
        f"# 修复与出谱报告：{slug}\n\n生成时间：{report['generated_at']}\n\n"
        + "\n".join(repair_markdown(relativize_paths(report, out_dir))),
        encoding="utf-8",
    )

    if args.json:
        import json

        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        summary = report["summary"]
        print(f"修复后乐谱：{report['repaired_score']}")
        print(
            f"校验：{summary['validate_status']}，问题 {summary['issues']} 项；"
            f"置信度 {summary['confidence']}，音符召回 {summary['note_recall']}"
        )
        for path in report["render"]["svg"]["files"]:
            print(f"SVG：{path}")
        print(f"报告：{md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
