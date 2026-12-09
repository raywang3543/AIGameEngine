#!/usr/bin/env python3
"""曲谱获取：按关键词检索 music21 内置曲库与 thesession.org，落地为 .abc / .musicxml。

用法：
  # 只列出候选
  python3 scripts/fetch_score.py --query "cooley's" --list
  # 取第 1 个候选（默认第 0 个）的第 0 个 setting
  python3 scripts/fetch_score.py --query "drowsy maggie" --source session --pick 0 --setting 0
  # music21 曲库（作曲家/曲名关键词）
  python3 scripts/fetch_score.py --query "bach" --source corpus --pick 0
"""
from __future__ import annotations

import argparse
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from msp_common import (  # noqa: E402
    DEFAULT_OUT_DIR,
    ensure_music_dir,
    ensure_runtime,
    log,
    slugify,
    write_json,
)

SESSION_BASE = "https://thesession.org"
USER_AGENT = "audio-make/1.0 (+https://thesession.org/api/)"

# thesession 的曲式 → ABC 拍号。API 只给 ABC 正文，不给 M:，必须自行推断。
TYPE_METER = {
    "reel": "4/4",
    "hornpipe": "4/4",
    "strathspey": "4/4",
    "march": "4/4",
    "barndance": "4/4",
    "highland": "4/4",
    "fling": "4/4",
    "set dance": "4/4",
    "country dance": "4/4",
    "air": "4/4",
    "slow air": "4/4",
    "song": "4/4",
    "ballad": "4/4",
    "swing": "4/4",
    "carol": "4/4",
    "tune": "4/4",
    "polka": "2/4",
    "jig": "6/8",
    "slide": "6/8",
    "quadrille": "6/8",
    "slip jig": "9/8",
    "waltz": "3/4",
    "mazurka": "3/4",
}
DEFAULT_METER = "4/4"

# 曲式 → ABC 速度标记（referent, BPM）。API 不给速度，而 music21/scoreproof 在谱面没有
# MetronomeMark 时按 120 BPM 渲染，对 6/8、9/8 曲目会明显偏慢，因此这里按曲式给一个惯用速度。
TYPE_TEMPO = {
    "reel": ("1/4", 120),
    "hornpipe": ("1/4", 108),
    "strathspey": ("1/4", 96),
    "march": ("1/4", 120),
    "barndance": ("1/4", 120),
    "highland": ("1/4", 112),
    "fling": ("1/4", 120),
    "set dance": ("1/4", 108),
    "country dance": ("1/4", 120),
    "air": ("1/4", 72),
    "slow air": ("1/4", 66),
    "song": ("1/4", 76),
    "ballad": ("1/4", 76),
    "swing": ("1/4", 120),
    "carol": ("1/4", 96),
    "tune": ("1/4", 120),
    "polka": ("1/4", 120),
    "jig": ("3/8", 116),
    "slide": ("3/8", 116),
    "quadrille": ("3/8", 112),
    "slip jig": ("3/8", 116),
    "waltz": ("1/4", 120),
    "mazurka": ("1/4", 120),
}
DEFAULT_TEMPO = ("1/4", 120)

MODE_WORDS = {
    "": "major",
    "major": "major",
    "maj": "major",
    "minor": "minor",
    "min": "minor",
    "m": "minor",
    "dorian": "dorian",
    "mixolydian": "mixolydian",
    "phrygian": "phrygian",
    "lydian": "lydian",
    "locrian": "locrian",
    "aeolian": "aeolian",
    "ionian": "ionian",
}


# --------------------------------------------------------------------------- #
# 检索
# --------------------------------------------------------------------------- #
def search_session(query: str, limit: int = 10, type_filter: str | None = None) -> list[dict]:
    import requests

    params = {"q": query, "format": "json", "perpage": min(max(limit * 3, 10), 50)}
    resp = requests.get(
        f"{SESSION_BASE}/tunes/search",
        params=params,
        headers={"User-Agent": USER_AGENT},
        timeout=30,
    )
    resp.raise_for_status()
    payload = resp.json()
    candidates = []
    for tune in payload.get("tunes", []):
        kind = (tune.get("type") or "").lower()
        if type_filter and kind != type_filter.lower():
            continue
        candidates.append(
            {
                "source": "session",
                "ref": tune.get("id"),
                "title": tune.get("name"),
                "alias": tune.get("alias"),
                "kind": kind,
                "url": tune.get("url"),
                "member": (tune.get("member") or {}).get("name"),
            }
        )
        if len(candidates) >= limit:
            break
    return candidates


# 检索到的 MetadataEntry 不能放进候选字典（要保持 JSON 可序列化），用缓存按路径回查
_CORPUS_ENTRIES: dict[str, object] = {}


def search_corpus(query: str, limit: int = 10) -> list[dict]:
    from music21 import corpus

    bundle = corpus.search(query)
    candidates = []
    for entry in bundle:
        meta = entry.metadata
        _CORPUS_ENTRIES[str(entry.corpusPath)] = entry
        candidates.append(
            {
                "source": "corpus",
                "ref": str(entry.corpusPath),
                "title": getattr(meta, "title", None) or Path(str(entry.corpusPath)).stem,
                "alias": None,
                "kind": getattr(meta, "genre", None),
                "url": f"music21-corpus:{entry.corpusPath}",
                "member": getattr(meta, "composer", None),
            }
        )
        if len(candidates) >= limit:
            break
    return candidates


def search(query: str, source: str, limit: int, type_filter: str | None) -> list[dict]:
    if source == "session":
        return search_session(query, limit, type_filter)
    if source == "corpus":
        return search_corpus(query, limit)
    # auto：thesession 优先（民间曲目更贴近“找一首曲子”的需求），再补 music21 曲库
    merged: list[dict] = []
    try:
        merged += search_session(query, limit, type_filter)
    except Exception as exc:  # noqa: BLE001
        log(f"thesession.org 检索失败，改用 music21 曲库：{exc}")
    if len(merged) < limit:
        try:
            merged += search_corpus(query, limit - len(merged))
        except Exception as exc:  # noqa: BLE001
            log(f"music21 曲库检索失败：{exc}")
    return merged


# --------------------------------------------------------------------------- #
# 取谱
# --------------------------------------------------------------------------- #
def abc_key_field(raw_key: str) -> tuple[str, str | None]:
    """thesession 的 key 形如 'Edorian' / 'Dmajor' / 'Bb'，转成 ABC 的 K: 写法。"""
    match = re.match(r"^([A-G][b#]?)(.*)$", (raw_key or "").strip())
    if not match:
        return "C major", f"无法解析调性字段 {raw_key!r}，回退到 C major"
    tonic, rest = match.group(1), match.group(2).strip().lower()
    mode = MODE_WORDS.get(rest)
    if mode is None:
        return f"{tonic} major", f"未知调式 {rest!r}，按 major 处理"
    return f"{tonic} {mode}", None


def split_leading_fields(body: str) -> tuple[dict[str, str], str]:
    """取出 abc 正文开头自带的字段行，返回 (字段字典, 剩余正文)。

    thesession 的 abc 正文用 `!` 把换行连成一行，有些 setting 会在正文开头自带
    `K:Cmin` 之类的字段行。若直接拼在合成头后面，music21 会把第二行 `K:` 之后的
    全部内容当成调性字段吞掉，解析出 0 个音符却不会报错。
    """
    parts = body.split("!")
    fields: dict[str, str] = {}
    index = 0
    while index < len(parts):
        match = re.match(r"^\s*([A-Za-z]):(.*)$", parts[index])
        if not match:
            break
        fields[match.group(1).upper()] = match.group(2).strip()
        index += 1
    return fields, "!".join(parts[index:]).lstrip()


def fetch_session_tune(tune_id: int, setting_index: int = 0) -> dict:
    import requests

    resp = requests.get(
        f"{SESSION_BASE}/tunes/{tune_id}",
        params={"format": "json"},
        headers={"User-Agent": USER_AGENT},
        timeout=30,
    )
    resp.raise_for_status()
    payload = resp.json()
    settings = payload.get("settings") or []
    if not settings:
        raise RuntimeError(f"thesession 曲目 {tune_id} 没有可用 setting")
    if not 0 <= setting_index < len(settings):
        raise RuntimeError(f"--setting 超出范围：该曲目共有 {len(settings)} 个 setting")

    setting = settings[setting_index]
    kind = (payload.get("type") or "").lower()
    meter = TYPE_METER.get(kind, DEFAULT_METER)
    warnings = []
    if kind not in TYPE_METER:
        warnings.append(f"未知曲式 {kind!r}，拍号按 {DEFAULT_METER} 推断，建议人工确认")
    key_field, key_warning = abc_key_field(setting.get("key") or "")
    if key_warning:
        warnings.append(key_warning)

    title = payload.get("name") or f"tune-{tune_id}"
    referent, bpm = TYPE_TEMPO.get(kind, DEFAULT_TEMPO)
    tempo_field = f"{referent}={bpm}"

    body = (setting.get("abc") or "").strip()
    body_fields, body = split_leading_fields(body)

    fields = {"X": "1", "T": title, "M": meter, "L": "1/8", "Q": tempo_field, "K": key_field}
    for letter, value in body_fields.items():
        if letter == "X":
            continue
        if letter in fields:
            if fields[letter] != value:
                warnings.append(f"正文自带 {letter}:{value}，以正文为准（接口字段为 {fields[letter]}）")
            fields[letter] = value
    extras = [letter for letter in body_fields if letter not in fields]

    header = [f"{letter}:{fields[letter]}" for letter in ("X", "T")]
    header += [f"{letter}:{body_fields[letter]}" for letter in extras]
    header += [f"{letter}:{fields[letter]}" for letter in ("M", "L", "Q", "K")]
    abc_text = "\n".join(header) + "\n" + body + "\n"
    return {
        "source": "session",
        "title": title,
        "kind": kind,
        "meter": fields["M"],
        "key": fields["K"],
        "tempo": fields["Q"],
        "url": payload.get("url"),
        "setting_id": setting.get("id"),
        "setting_url": setting.get("url"),
        "setting_count": len(settings),
        "setting_member": (setting.get("member") or {}).get("name"),
        "abc_header": header,
        "abc": abc_text,
        "warnings": warnings,
        "license_note": "thesession.org 曲目由社区贡献，公开再分发前请确认权利状况",
    }


def fetch_corpus_entry(corpus_path: str) -> dict:
    from music21 import corpus

    entry = _CORPUS_ENTRIES.get(str(corpus_path))
    score = None
    errors = []
    # 优先用检索条目的 parse()：部分条目的 corpusPath 不能直接交给 corpus.parse()
    for loader in (
        (lambda: entry.parse()) if entry is not None else None,
        lambda: corpus.parse(corpus_path),
    ):
        if loader is None:
            continue
        try:
            score = loader()
            break
        except Exception as exc:  # noqa: BLE001
            errors.append(str(exc))
    if score is None:
        raise RuntimeError(f"music21 曲库条目 {corpus_path} 解析失败：{'；'.join(errors)[:300]}")

    meta = score.metadata
    return {
        "source": "corpus",
        "title": (getattr(meta, "title", None) if meta else None) or Path(corpus_path).stem,
        "kind": getattr(meta, "genre", None) if meta else None,
        "meter": None,
        "key": None,
        "tempo": None,
        "url": f"music21-corpus:{corpus_path}",
        "score": score,
        "warnings": [],
        "license_note": "music21 曲库各作品版权独立，公开再分发前请确认权利状况",
    }


def materialise(info: dict, out_root: Path, name: str | None) -> dict:
    """把取到的谱写进 output/<音乐名>/，并用 music21 解析一次以确认可用。"""
    from music21 import converter

    slug = slugify(name or info["title"])
    out_dir = ensure_music_dir(out_root, slug)
    if info["source"] == "session":
        path = out_dir / f"{slug}.source.abc"
        path.write_text(info["abc"], encoding="utf-8")
        score = converter.parse(str(path), format="abc")
    else:
        path = out_dir / f"{slug}.source.musicxml"
        info["score"].write("musicxml", fp=str(path))
        score = converter.parse(str(path))

    note_count = len(score.recurse().notes)
    if note_count == 0:
        raise RuntimeError(
            f"解析到的乐谱没有任何音符：{path}\n"
            "  源谱可能含无法识别的字段行或格式异常；换一个 setting，或检查源文件后再试。"
        )

    info = {k: v for k, v in info.items() if k not in ("abc", "score")}
    info.update(
        {
            "slug": slug,
            "path": str(path),
            "out_dir": str(out_dir),
            "parts": len(score.parts),
            "notes": note_count,
            "duration_ql": float(score.duration.quarterLength),
            "measures": max((len(p.getElementsByClass("Measure")) for p in score.parts), default=0),
        }
    )
    return info


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def add_fetch_args(parser: argparse.ArgumentParser) -> None:
    group = parser.add_argument_group("曲谱获取")
    group.add_argument("--query", help="检索关键词（曲名 / 作曲家 / 风格）")
    group.add_argument(
        "--source",
        choices=["auto", "session", "corpus"],
        default="auto",
        help="检索来源：thesession.org / music21 内置曲库 / 两者（默认 auto）",
    )
    group.add_argument("--type", dest="type_filter", help="thesession 曲式过滤，如 reel / jig / waltz")
    group.add_argument("--limit", type=int, default=10, help="候选数量（默认 10）")
    group.add_argument("--pick", type=int, default=0, help="选用第几个候选（从 0 开始）")
    group.add_argument("--setting", type=int, default=0, help="thesession：选用第几个 setting（从 0 开始）")
    group.add_argument("--list", action="store_true", help="只列出候选，不取谱")


def fetch(args) -> dict:
    """执行检索与取谱，返回可供下游使用的 info 字典。"""
    if not args.query:
        raise SystemExit("需要 --query 关键词，或用 --input 指定本地乐谱")

    candidates = search(args.query, args.source, args.limit, args.type_filter)
    if not candidates:
        raise SystemExit(f"未检索到与 {args.query!r} 相关的曲目（source={args.source}）")

    if args.list:
        return {"candidates": candidates, "listed": True}

    if not 0 <= args.pick < len(candidates):
        raise SystemExit(f"--pick 超出范围：共 {len(candidates)} 个候选")
    chosen = candidates[args.pick]

    if chosen["source"] == "session":
        info = fetch_session_tune(int(chosen["ref"]), args.setting)
        time.sleep(0.4)  # 对公开 API 保持克制
    else:
        info = fetch_corpus_entry(chosen["ref"])

    info["query"] = args.query
    info["candidates"] = candidates
    info["picked_index"] = args.pick
    return materialise(info, Path(args.out_dir), getattr(args, "name", None))


def _print_candidates(candidates: list[dict]) -> None:
    print(f"共 {len(candidates)} 个候选：")
    for i, c in enumerate(candidates):
        alias = f"（别名：{c['alias']}）" if c.get("alias") else ""
        who = f" | {c['member']}" if c.get("member") else ""
        print(f"  [{i}] {c['source']:<7} {c['title']}{alias} | {c.get('kind') or '-'}{who}")
        print(f"      {c['url']}")


def main() -> int:
    parser = argparse.ArgumentParser(description="按关键词检索并获取曲谱")
    add_fetch_args(parser)
    parser.add_argument(
        "--out-dir",
        default=DEFAULT_OUT_DIR,
        help=f"输出根目录（默认 ./{DEFAULT_OUT_DIR}）；每首音乐会在其下建一个以音乐名为名的子目录",
    )
    parser.add_argument("--name", help="输出文件名（不含扩展名）")
    parser.add_argument("--json", action="store_true", help="输出 JSON")
    args = parser.parse_args()

    ensure_runtime()
    result = fetch(args)

    if result.get("listed"):
        if args.json:
            import json

            print(json.dumps(result, ensure_ascii=False, indent=2))
        else:
            _print_candidates(result["candidates"])
        return 0

    write_json(Path(result["path"]).parent / f"{result['slug']}.fetch.json", result)
    if args.json:
        import json

        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"来源：{result['source']}  {result['url']}")
        print(f"曲名：{result['title']}  曲式：{result.get('kind') or '-'}  调性：{result.get('key') or '-'}")
        print(f"文件：{result['path']}")
        print(f"规模：{result['parts']} 声部 / {result['measures']} 小节 / {result['notes']} 音符")
        for w in result.get("warnings", []):
            print(f"注意：{w}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
