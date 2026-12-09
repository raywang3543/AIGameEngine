#!/usr/bin/env python3
"""一键编排：取谱（或读入本地乐谱）→ 二次创作 → scoreproof 修复 + SVG → MIDI/WAV/MP3 + 报告。

三种入口：
  # 1) 本地 .abc / .musicxml
  python3 scripts/pipeline.py --input tune.abc --out-dir out --harmonize arpeggio
  # 2) 关键词检索（thesession.org + music21 曲库）
  python3 scripts/pipeline.py --query "drowsy maggie" --source session --out-dir out
  # 3) 只看候选
  python3 scripts/pipeline.py --query "cooley's" --list
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from compose import add_compose_args, apply_ops, has_compose_ops, load_score, save_score  # noqa: E402
from fetch_score import add_fetch_args, fetch  # noqa: E402
from msp_common import (  # noqa: E402
    DEFAULT_OUT_DIR,
    ensure_music_dir,
    ensure_runtime,
    human_size,
    music21_version,
    now_iso,
    relativize_paths,
    scoreproof_version,
    slugify,
)
from render_audio import add_audio_args, audio_markdown, render_audio  # noqa: E402
from repair_render import add_repair_args, repair_and_render, repair_markdown  # noqa: E402

# 交付目录只保留这 6 类文件（单页谱面时恰好 6 个；多页谱面时 SVG 按页拆成多个）
FINAL_OUTPUT_KINDS = ("musicxml", "svg", "mid", "wav", "mp3", "report_md")
REPORT_NAME = "Report.md"
OUTPUT_LABELS = {
    "musicxml": "最终乐谱 (MusicXML)",
    "svg": "五线谱 (SVG)",
    "mid": "MIDI",
    "wav": "WAV",
    "mp3": "MP3",
    "report_md": "报告",
}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="乐谱管线：取谱 → 二次创作 → 修复出谱 → 音频",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    source = parser.add_argument_group("输入（二选一）")
    source.add_argument("--input", help="本地乐谱：.abc / .musicxml / .mxl / .mid")
    add_fetch_args(parser)
    add_compose_args(parser)
    add_repair_args(parser)
    add_audio_args(parser)
    parser.add_argument(
        "--out-dir",
        default=DEFAULT_OUT_DIR,
        help=f"输出根目录（默认 ./{DEFAULT_OUT_DIR}）；每首音乐会在其下建一个以音乐名为名的子目录",
    )
    parser.add_argument("--name", help="输出文件名（不含扩展名）")
    parser.add_argument(
        "--keep-intermediates",
        action="store_true",
        help="保留中间产物（原始谱/编曲谱/修复谱/各步 JSON 报告/PNG 预览）；默认清理，交付目录只留 6 类文件",
    )
    parser.add_argument("--json", action="store_true", help="输出 JSON")
    return parser


def _source_section(input_info: dict) -> list[str]:
    lines = ["## 来源", ""]
    if input_info["mode"] == "local":
        lines += [f"- 本地文件：`{input_info['path']}`（{input_info['format']}）", ""]
        return lines
    lines += [
        f"- 检索词：{input_info.get('query')}",
        f"- 来源：{input_info.get('source')}　{input_info.get('url')}",
        f"- 曲名：{input_info.get('title')}　曲式：{input_info.get('kind') or '-'}　"
        f"调性：{input_info.get('key') or '-'}　拍号：{input_info.get('meter') or '-'}　"
        f"速度：{input_info.get('tempo') or '未标注'}",
        f"- 取谱规模：{input_info.get('parts')} 声部 / {input_info.get('measures')} 小节 / "
        f"{input_info.get('notes')} 音符（原始谱已并入最终乐谱，交付目录不单独保留）",
    ]
    if input_info.get("setting_id"):
        lines.append(
            f"- 选用 setting #{input_info.get('setting_id')}（共 {input_info.get('setting_count')} 个，"
            f"贡献者 {input_info.get('setting_member') or '未知'}）"
        )
    if input_info.get("license_note"):
        lines.append(f"- 权利提示：{input_info['license_note']}")
    lines.append("")
    return lines


def _arrangement_section(entries: list[dict]) -> list[str]:
    lines = ["## 二次创作", ""]
    if not entries:
        lines += ["未指定二次创作操作；仅做规范化（补齐声部名与空小节）后进入修复与出谱。", ""]
        return lines
    lines += [f"共 {len(entries)} 项操作（按固定顺序应用）：", ""]
    lines += [f"{i}. **[{e['op']}]** {e['detail']}" for i, e in enumerate(entries, 1)]
    lines.append("")
    return lines


def _outputs_section(report: dict, base_dir: Path) -> list[str]:
    def _size(path: str) -> int:
        target = Path(path)
        target = target if target.is_absolute() else (base_dir / target)
        return target.stat().st_size if target.exists() else 0

    lines = ["## 产物清单", "", "| 类型 | 文件 | 大小 |", "| --- | --- | --- |"]
    for kind, path in report["outputs"].items():
        # 报告自身在生成清单时尚未落盘，大小标为「—」而不是误导性的 0B
        size = "—" if kind == "report_md" else human_size(_size(path))
        lines.append(f"| {OUTPUT_LABELS.get(kind, kind)} | `{path}` | {size} |")
    # 多页谱面的其余页
    svg_files = report["repair"]["render"]["svg"]["files"]
    for page, path in enumerate(svg_files[1:], start=2):
        lines.append(f"| svg（第 {page} 页） | `{path}` | {human_size(_size(path))} |")
    lines.append("")
    return lines


def _notes_section(notes: list[str]) -> list[str]:
    if not notes:
        return []
    return ["## 注意事项", ""] + [f"- {n}" for n in notes] + [""]


def finalize_output(out_dir: Path, slug: str, report: dict, keep_intermediates: bool = False) -> dict:
    """把 output/<name>/ 规整成只含交付文件的目录。

    交付文件（单页谱面时恰好 6 个）：
      <name>.musicxml / <name>.svg / <name>.mid / <name>.wav / <name>.mp3 / Report.md
    多页谱面时 SVG 按页拆成多个文件，其余 5 类各 1 个。

    中间产物（原始谱、编曲谱、修复谱、各步 JSON 报告、PNG 预览）在报告写完后清理。
    报告里所有指向中间乐谱的路径统一收敛到最终乐谱，避免出现已删除文件的死链。
    """
    import shutil

    final_score = out_dir / f"{slug}.musicxml"
    repaired = Path(report["outputs"]["repaired"])
    if final_score.resolve() != repaired.resolve():
        if keep_intermediates:
            shutil.copy2(repaired, final_score)
        else:
            if final_score.exists():
                final_score.unlink()
            repaired.replace(final_score)

    svg_files = [str(p) for p in report["repair"]["render"]["svg"]["files"]]
    report_md = out_dir / REPORT_NAME

    # 路径净化：中间乐谱的引用统一改为最终乐谱（清理后依然有效）
    final_str = str(final_score)
    repair = report["repair"]
    repair["input"]["path"] = final_str
    repair["input"]["format"] = "musicxml"
    repair["repaired_score"] = final_str
    report["audio"]["source"] = final_str
    if report["input"].get("mode") == "retrieved":
        report["input"]["path"] = final_str
    if not keep_intermediates:
        # PNG 预览会被清理，报告里不再引用它
        repair["render"]["png"] = None

    report["outputs"] = {
        "musicxml": final_str,
        "svg": svg_files[0],
        "mid": report["audio"]["midi"]["path"],
        "wav": report["audio"]["wav"]["path"],
        "mp3": report["audio"]["mp3"]["path"],
        "report_md": str(report_md),
    }

    # 报告路径相对报告文件所在目录，整个输出目录移动后依然有效
    report_rel = relativize_paths(report, out_dir)
    md_lines = [
        f"# 乐谱处理报告：{slug}",
        "",
        f"生成时间：{report['generated_at']}　工具：scoreproof {report['tools']['scoreproof']} / "
        f"music21 {report['tools']['music21']}",
        "",
        "> 交付目录只保留最终乐谱、SVG 五线谱、WAV、MIDI、MP3 与本报告；中间产物已在生成后清理，"
        f"报告中的乐谱路径统一指向最终谱面 `{final_score.name}`。"
        + ("（本次使用 --keep-intermediates 保留了中间产物。）" if keep_intermediates else ""),
        "",
    ]
    md_lines += _source_section(report_rel["input"])
    md_lines += _arrangement_section(report_rel["arrangement"])
    md_lines += repair_markdown(report_rel["repair"])
    md_lines += audio_markdown(report_rel["audio"])
    md_lines += _outputs_section(report_rel, out_dir)
    md_lines += _notes_section(report_rel["notes"])
    report_md.write_text("\n".join(md_lines), encoding="utf-8")

    # 清理：只删技能自己生成的产物，跳过隐藏文件（.DS_Store 等），保留全部 SVG 页
    keep = {Path(p).resolve() for p in report["outputs"].values()}
    keep |= {Path(p).resolve() for p in svg_files}
    removed: list[str] = []
    if not keep_intermediates:
        for path in sorted(out_dir.iterdir()):
            if not path.is_file() or path.name.startswith("."):
                continue
            if path.resolve() in keep:
                continue
            if not (path.name.startswith(slug) or path.name == REPORT_NAME):
                continue
            path.unlink()
            removed.append(path.name)

    # 完整性校验放在清理之后，确保交付文件确实还在
    for kind in FINAL_OUTPUT_KINDS:
        target = Path(report["outputs"][kind])
        if not target.exists() or target.stat().st_size == 0:
            raise RuntimeError(f"交付文件缺失或为空：{kind} -> {target}")
    for path in svg_files:
        if not Path(path).exists() or Path(path).stat().st_size == 0:
            raise RuntimeError(f"SVG 页面缺失或为空：{path}")

    report["cleanup"] = {"kept_intermediates": keep_intermediates, "removed": removed}
    return report


def run(args) -> dict:
    notes: list[str] = []

    # 1) 输入
    if args.input:
        source = Path(args.input).expanduser().resolve()
        if not source.exists():
            raise SystemExit(f"找不到输入乐谱：{source}")
        slug = slugify(args.name or source.stem)
        out_dir = ensure_music_dir(args.out_dir, slug)
        input_info = {"mode": "local", "path": str(source), "format": source.suffix.lstrip(".").lower()}
    else:
        fetched = fetch(args)
        if fetched.get("listed"):
            return fetched
        slug = fetched["slug"]
        source = Path(fetched["path"])
        # 取谱阶段已经在 output/<音乐名>/ 下落好原始谱，这里沿用同一个目录
        out_dir = ensure_music_dir(args.out_dir, slug)
        input_info = {"mode": "retrieved", **{k: v for k, v in fetched.items() if k not in ("candidates", "out_dir")}}
        input_info["candidates"] = len(fetched.get("candidates") or [])
        notes += fetched.get("warnings", [])

    # 2) 二次创作（顺带确认谱面是否标注了速度）
    from music21 import tempo as tempo_mod

    score = load_score(source)
    if not list(score.recurse().notes):
        raise SystemExit(f"输入乐谱解析后没有任何音符：{source}（请检查源文件格式）")
    arrangement: list[dict] = []
    if has_compose_ops(args):
        score, arrangement = apply_ops(score, args)
        if any(e["op"] == "harmonize" for e in arrangement):
            notes.append("和声编配使用启发式规则选和弦，建议人工听审后再对外使用。")

    # 补齐声部名：占位名（"MusicXML Part"）会让 scoreproof 每次都报一条修复项
    parts = list(score.parts)
    for index, part in enumerate(parts):
        if not part.partName:
            part.partName = "Melody" if len(parts) == 1 else f"Part {index + 1}"

    # 即使没有创作操作也落一份规范化乐谱，后续修复与出谱都以它为输入
    arranged_path = save_score(score, out_dir / f"{slug}.arranged.musicxml")
    if not list(score.recurse().getElementsByClass(tempo_mod.MetronomeMark)):
        notes.append("谱面未标注速度，音频按 120 BPM 渲染；需要其它速度请加 --tempo。")

    # 3) scoreproof 修复 + 报告 + SVG
    repair = repair_and_render(arranged_path, out_dir, slug, args.page_size, args.png)

    # 4) MIDI / WAV / MP3（基于修复后的乐谱，保证音频与谱面一致）
    audio = render_audio(
        Path(repair["repaired_score"]),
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
    notes += audio.get("notes", [])

    outputs = {
        "source": str(source),
        "arranged": str(arranged_path),
        "repaired": repair["repaired_score"],
        "svg": repair["render"]["svg"]["files"][0],
        "mid": audio["midi"]["path"],
        "wav": audio["wav"]["path"],
        "mp3": audio["mp3"]["path"],
    }
    missing = [kind for kind in ("mid", "svg", "wav", "mp3") if not Path(outputs[kind]).exists()]
    if missing:
        raise RuntimeError(f"管线未产出必需文件：{', '.join(missing)}")

    report = {
        "generated_at": now_iso(),
        "slug": slug,
        "tools": {"scoreproof": scoreproof_version(), "music21": music21_version()},
        "input": input_info,
        "arrangement": arrangement,
        "repair": repair,
        "audio": audio,
        "outputs": outputs,
        "notes": notes,
    }
    # 规整交付目录：定名最终乐谱 / Report.md，净化路径，写报告，清理中间产物并校验
    return finalize_output(out_dir, slug, report, keep_intermediates=args.keep_intermediates)


def _summary_lines(report: dict) -> list[str]:
    info = report["input"]
    lines = []
    if info["mode"] == "retrieved":
        lines.append(f"来源：{info.get('source')} {info.get('url')}（{info.get('title')}）")
    else:
        lines.append(f"来源：本地文件 {info['path']}")

    arrangement = report["arrangement"]
    lines.append(
        "二次创作：" + ("；".join(e["op"] for e in arrangement) if arrangement else "无（原样处理）")
    )
    summary = report["repair"]["summary"]
    lines.append(
        f"修复：状态 {summary['validate_status']}，问题 {summary['issues']} 项，"
        f"修复规则 {summary['fix_rules']} 条，置信度 {summary['confidence']}，"
        f"音符召回 {summary['note_recall']}"
    )
    svg = report["repair"]["render"]["svg"]
    lines.append(f"五线谱：{svg['files'][0]}（{svg['pages']} 页）")
    audio = report["audio"]
    lines.append(
        f"音频：{audio['audio']['duration_s']} 秒　MIDI {human_size(audio['midi']['bytes'])} / "
        f"WAV {human_size(audio['wav']['bytes'])} / MP3 {human_size(audio['mp3']['bytes'])}"
    )
    lines.append(f"报告：{report['outputs']['report_md']}")
    cleanup = report.get("cleanup") or {}
    if cleanup.get("kept_intermediates"):
        lines.append("中间产物：已保留（--keep-intermediates）")
    else:
        lines.append(f"交付目录：已清理 {len(cleanup.get('removed', []))} 个中间产物，只保留 6 类交付文件")
    for note in report.get("notes", []):
        lines.append(f"注意：{note}")
    return lines


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    ensure_runtime()

    if not args.input and not args.query:
        parser.error("需要 --input 指定本地乐谱，或用 --query 关键词检索")

    result = run(args)

    if result.get("listed"):
        if args.json:
            import json

            print(json.dumps(result, ensure_ascii=False, indent=2))
        else:
            from fetch_score import _print_candidates

            _print_candidates(result["candidates"])
        return 0

    if args.json:
        import json

        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print("\n".join(_summary_lines(result)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
