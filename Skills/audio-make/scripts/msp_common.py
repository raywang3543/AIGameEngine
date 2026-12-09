#!/usr/bin/env python3
"""共享运行时层：依赖自举、路径、scoreproof 调用、音色库/编码器解析、报告工具。

所有脚本都先经过 ensure_runtime()：
  * 当前解释器缺依赖时，自动 re-exec 到技能自带的 .venv（由 setup_env.py 创建）；
  * 没有 .venv 时给出明确的安装指引并退出，不做半途而废的尝试。

可移植性约定：除 Python 解释器与 pip 依赖外不依赖任何本机文件或命令行程序。
默认音色库放在技能目录 assets/soundfonts/basic/ 下（进阶库放 advanced/ 按需指定，缺失时由 setup_env.py 下载），
WAV 由 tinysoundfont 进程内渲染，MP3 由 lameenc 进程内编码。
"""
from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import warnings
from datetime import datetime, timezone
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = SKILL_DIR / "scripts"
VENV_DIR = SKILL_DIR / ".venv"
REQUIREMENTS = SKILL_DIR / "requirements.txt"

REQUIRED_MODULES = ("music21", "scoreproof", "pydub", "requests", "tinysoundfont", "lameenc")
MIN_PYTHON = (3, 12)
DEFAULT_OUT_DIR = "output"

ASSETS_DIR = SKILL_DIR / "assets"
SOUNDFONT_DIR = ASSETS_DIR / "soundfonts"
# 音色库分两级：默认库在基础版（basic），进阶库放 advanced（按显式参数/标签推断选用）。
# 扫描顺序仍为 advanced → basic，仅用于裸名/通配兜底；默认库由 SOUNDFONT_LOCAL 指定。
SOUNDFONT_ADVANCED_DIR = SOUNDFONT_DIR / "advanced"
SOUNDFONT_BASIC_DIR = SOUNDFONT_DIR / "basic"
SOUNDFONT_SEARCH_DIRS = (SOUNDFONT_ADVANCED_DIR, SOUNDFONT_BASIC_DIR)
SOUNDFONT_LOCAL = SOUNDFONT_BASIC_DIR / "GeneralUser-GS.sf2"
SOUNDFONT_URL = (
    "https://raw.githubusercontent.com/mrbumpy409/GeneralUser-GS/master/GeneralUser-GS.sf2"
)


# --------------------------------------------------------------------------- #
# 运行时自举
# --------------------------------------------------------------------------- #
def log(message: str) -> None:
    print(f"[msp] {message}", file=sys.stderr, flush=True)


def modules_available() -> bool:
    for name in REQUIRED_MODULES:
        try:
            if importlib.util.find_spec(name) is None:
                return False
        except (ImportError, ValueError):
            return False
    return True


def ensure_runtime() -> None:
    """保证后续导入的第三方依赖可用，必要时切换到技能 venv。"""
    if os.environ.get("MSP_BOOTSTRAPPED") == "1":
        if not modules_available():
            _die_missing_deps()
        return

    if sys.version_info >= MIN_PYTHON and modules_available():
        return

    venv_python = VENV_DIR / "bin" / "python"
    if venv_python.exists():
        env = dict(os.environ, MSP_BOOTSTRAPPED="1")
        os.execve(str(venv_python), [str(venv_python), *sys.argv], env)

    _die_missing_deps()


def _die_missing_deps() -> None:
    sys.stderr.write(
        "运行环境不满足要求：\n"
        f"  * 当前解释器 {sys.version.split()[0]}（需要 >= {MIN_PYTHON[0]}.{MIN_PYTHON[1]}）\n"
        f"  * 依赖模块：{', '.join(REQUIRED_MODULES)}\n"
        "请先执行一次环境准备：\n"
        f"  python3 {SCRIPTS_DIR / 'setup_env.py'}\n"
    )
    sys.exit(2)


# --------------------------------------------------------------------------- #
# scoreproof 调用（统一走子进程 CLI，保证与人工排查时行为一致）
# --------------------------------------------------------------------------- #
def run_scoreproof(args: list[str], check: bool = True) -> subprocess.CompletedProcess:
    cmd = [sys.executable, "-m", "scoreproof", *args]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if check and proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()[:600]
        raise RuntimeError(f"scoreproof {' '.join(args)} 失败（rc={proc.returncode}）：{detail}")
    return proc


def run_scoreproof_json(args: list[str]) -> dict:
    proc = run_scoreproof([*args, "--json"])
    text = proc.stdout.strip()
    start = text.find("{")
    if start < 0:
        raise RuntimeError(f"scoreproof 未返回 JSON：{text[:300]!r}")
    return json.loads(text[start:])


def scoreproof_version() -> str:
    try:
        from importlib.metadata import version

        return version("scoreproof")
    except Exception:  # pragma: no cover - 仅用于报告展示
        return "unknown"


def music21_version() -> str:
    try:
        import music21

        return music21.__version__
    except Exception:  # pragma: no cover
        return "unknown"


# --------------------------------------------------------------------------- #
# 音色库（技能目录内，缺失时按需下载）
# --------------------------------------------------------------------------- #
def _valid_soundfont(path: Path) -> bool:
    return path.is_file() and path.stat().st_size > 100_000


def download_soundfont(target: Path | None = None, force: bool = False) -> Path:
    """把 GM 音色库下载到技能目录（默认 assets/soundfonts/basic/GeneralUser-GS.sf2）。"""
    import urllib.request

    target = Path(target) if target else SOUNDFONT_LOCAL
    if _valid_soundfont(target) and not force:
        log(f"音色库已存在：{target}")
        return target

    target.parent.mkdir(parents=True, exist_ok=True)
    log(f"下载 GM 音色库到 {target} …")
    tmp = target.with_suffix(target.suffix + ".part")
    req = urllib.request.Request(SOUNDFONT_URL, headers={"User-Agent": "audio-make/1.0"})
    with urllib.request.urlopen(req, timeout=300) as resp, open(tmp, "wb") as fh:
        shutil.copyfileobj(resp, fh)
    with open(tmp, "rb") as fh:
        if fh.read(4) != b"RIFF":
            tmp.unlink(missing_ok=True)
            raise SystemExit("下载的音色库不是有效 SF2（缺少 RIFF 头），已删除")
    tmp.replace(target)
    log(f"音色库就绪：{target}（{target.stat().st_size / 1e6:.1f} MB）")
    return target


def find_soundfont(explicit: str | None = None) -> Path | None:
    """按优先级解析音色库：显式参数 → MSP_SOUNDFONT → 默认库 basic/GeneralUser-GS.sf2 → 目录扫描。

    默认库固定为基础版下的 GeneralUser-GS.sf2；只有显式参数、MSP_SOUNDFONT 或 manifest
    标签推断才会选中 advanced/ 下的进阶库。裸名/通配兜底时目录扫描顺序为 advanced/ → basic/。
    故意不找系统音色库（~/Library、/usr/share/sounds 等）：技能要在任何机器上表现一致，
    缺音色库时由 setup_env.py 下载到技能目录。
    """
    candidates: list[str] = []
    if explicit:
        candidates.append(explicit)
    if os.environ.get("MSP_SOUNDFONT"):
        candidates.append(os.environ["MSP_SOUNDFONT"])
    candidates.append(str(SOUNDFONT_LOCAL))

    for raw in candidates:
        path = Path(raw).expanduser()
        if _valid_soundfont(path):
            return path
        # 裸文件名（无目录部分）时，按 advanced → basic 顺序在技能音色库目录下找
        if path.parent == Path("."):
            for directory in SOUNDFONT_SEARCH_DIRS:
                named = directory / path.name
                if _valid_soundfont(named):
                    return named

    for pattern in ("*.sf2", "*.sf3"):
        for directory in SOUNDFONT_SEARCH_DIRS:
            for path in sorted(directory.glob(pattern)):
                if _valid_soundfont(path):
                    return path
    return None


# --------------------------------------------------------------------------- #
# MP3 编码器（lameenc 为主，ffmpeg 仅作回退）
# --------------------------------------------------------------------------- #
def _binary_works(path: str | None) -> bool:
    if not path:
        return False
    try:
        subprocess.run([path, "-version"], check=True, capture_output=True, timeout=30)
        return True
    except Exception:
        return False


def find_ffmpeg() -> str | None:
    """定位可用的 ffmpeg：MSP_FFMPEG → imageio-ffmpeg 自带二进制 → 系统 PATH。"""
    candidates: list[str | None] = [os.environ.get("MSP_FFMPEG")]
    try:
        import imageio_ffmpeg

        candidates.append(imageio_ffmpeg.get_ffmpeg_exe())
    except Exception:  # noqa: BLE001 - 没装 imageio-ffmpeg 就走系统 ffmpeg
        pass
    candidates.append(shutil.which("ffmpeg"))
    for path in candidates:
        if _binary_works(path):
            return path
    return None


def find_ffprobe() -> str | None:
    """ffprobe 只在读取非 WAV 音频时需要；本管线只导出，不依赖它。"""
    path = os.environ.get("MSP_FFPROBE") or shutil.which("ffprobe")
    return path if _binary_works(path) else None


def load_pydub():
    """导入 pydub，并屏蔽它“找不到 ffmpeg”的告警。

    本管线默认用 lameenc 编码 MP3，pydub 只负责读 WAV / 淡出 / 取时长，
    不需要 ffmpeg；不屏蔽的话每次运行都会多一条误导性告警。
    """
    with warnings.catch_warnings():
        warnings.filterwarnings("ignore", message="Couldn't find ffmpeg", category=RuntimeWarning)
        warnings.filterwarnings("ignore", category=SyntaxWarning)
        from pydub import AudioSegment

    return AudioSegment


def patch_pydub_converters() -> tuple[str | None, str | None]:
    """把 pydub 指向真正可用的 ffmpeg/ffprobe（仅 MP3 回退路径需要）。"""
    AudioSegment = load_pydub()

    ffmpeg, ffprobe = find_ffmpeg(), find_ffprobe()
    if ffmpeg:
        AudioSegment.converter = ffmpeg
    if ffprobe:
        AudioSegment.ffprobe = ffprobe
    return ffmpeg, ffprobe


# --------------------------------------------------------------------------- #
# 报告路径：统一写成相对报告文件的路径
# --------------------------------------------------------------------------- #
def relativize_paths(payload, report_dir: str | Path):
    """把报告结构里的绝对路径改写成相对报告所在目录的路径（递归）。

    这样把整个输出目录复制或移动到别处后，报告里的路径依然有效。
    非路径字符串（URL、说明文字等）原样保留。
    """
    base = Path(report_dir).resolve()

    def convert(value):
        if isinstance(value, dict):
            return {key: convert(item) for key, item in value.items()}
        if isinstance(value, (list, tuple)):
            return [convert(item) for item in value]
        if isinstance(value, str) and os.path.isabs(value):
            try:
                return os.path.relpath(value, base)
            except ValueError:  # 跨盘符（Windows）时无法相对化，保留绝对路径
                return value
        return value

    return convert(payload)


# --------------------------------------------------------------------------- #
# 通用小工具
# --------------------------------------------------------------------------- #
def slugify(text: str, fallback: str = "score") -> str:
    cleaned = re.sub(r"[^0-9A-Za-z\u4e00-\u9fff]+", "-", str(text or "").strip().lower())
    return cleaned.strip("-")[:60] or fallback


def now_iso() -> str:
    return datetime.now(timezone.utc).astimezone().isoformat(timespec="seconds")


def write_json(path: Path, payload) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return path


def read_json(path: Path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def ensure_out_dir(path: str | Path) -> Path:
    out = Path(path).expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)
    return out


def ensure_music_dir(root: str | Path, slug: str) -> Path:
    """每首音乐在输出根目录下独占一个子目录（默认 output/<音乐名>/）。

    这样多次生成的产物不会互相覆盖，也便于整首曲子连同报告一起移动或删除。
    """
    out = Path(root).expanduser().resolve() / slug
    out.mkdir(parents=True, exist_ok=True)
    return out


def emit(payload: dict, as_json: bool) -> None:
    """统一出口：--json 时只打印 JSON，否则打印人类可读摘要。"""
    if as_json:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    else:
        for line in payload.get("summary_lines", []):
            print(line)


def human_size(num_bytes: int) -> str:
    size = float(num_bytes)
    for unit in ("B", "KB", "MB", "GB"):
        if size < 1024 or unit == "GB":
            return f"{size:.1f}{unit}" if unit != "B" else f"{int(size)}B"
        size /= 1024
    return f"{size:.1f}GB"
