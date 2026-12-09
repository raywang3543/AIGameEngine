#!/usr/bin/env python3
"""一次性环境准备：创建技能虚拟环境、安装 pip 依赖、把 GM 音色库下载到技能目录。

不需要任何系统级安装（无 brew、无 fluidsynth、无 ffmpeg、无 uv）：
  * 虚拟环境用 Python 标准库 venv 在技能目录内创建，依赖用 pip 安装；
  * WAV 由 tinysoundfont 进程内渲染，MP3 由 lameenc 进程内编码；
  * 默认音色库放在 assets/soundfonts/basic/ 下（进阶库放 advanced/ 按需使用），随技能目录一起迁移。

用法：
  python3 scripts/setup_env.py                    # 建 .venv + 装依赖 + 准备音色库
  python3 scripts/setup_env.py --skip-soundfont   # 只装 Python 依赖
  python3 scripts/setup_env.py --force-soundfont  # 强制重新下载音色库
  python3 scripts/setup_env.py --force-venv       # 删除并重建虚拟环境
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from msp_common import (  # noqa: E402
    REQUIREMENTS,
    SKILL_DIR,
    SOUNDFONT_LOCAL,
    VENV_DIR,
    download_soundfont,
    log,
)

MIN_PYTHON = (3, 12)


def run(cmd: list[str], **kwargs) -> subprocess.CompletedProcess:
    log("执行: " + " ".join(str(c) for c in cmd))
    return subprocess.run(cmd, check=True, **kwargs)


def _python_version(path: str) -> tuple[int, int] | None:
    try:
        out = subprocess.run(
            [path, "-c", "import sys; print(sys.version_info[0], sys.version_info[1])"],
            capture_output=True,
            text=True,
            timeout=30,
        )
        if out.returncode != 0:
            return None
        major, minor = (int(part) for part in out.stdout.split()[:2])
        return major, minor
    except Exception:  # noqa: BLE001
        return None


def find_base_python(preferred: str) -> str:
    """找一个 >= 3.12 的解释器来建虚拟环境。"""
    candidates = [f"python{preferred}", "python3.12", "python3.13", "python3.14", "python3", sys.executable]
    seen: set[str] = set()
    for name in candidates:
        path = shutil.which(name) or (name if Path(name).is_file() else None)
        if not path or path in seen:
            continue
        seen.add(path)
        version = _python_version(path)
        if version and version >= MIN_PYTHON:
            return path
    raise SystemExit(
        f"找不到 Python >= {MIN_PYTHON[0]}.{MIN_PYTHON[1]} 的解释器。\n"
        "  请先安装（例如 python.org 安装包或 pyenv），再重试 setup_env.py。"
    )


def _has_pip(python: Path) -> bool:
    try:
        return subprocess.run([str(python), "-m", "pip", "--version"], capture_output=True, timeout=60).returncode == 0
    except Exception:  # noqa: BLE001
        return False


def create_venv(python_version: str, force: bool) -> Path:
    """用标准库 venv 在技能目录内建虚拟环境，并用 pip 安装依赖（不使用 uv）。"""
    if VENV_DIR.exists() and force:
        shutil.rmtree(VENV_DIR)
    venv_python = VENV_DIR / "bin" / "python"

    base = find_base_python(python_version)
    log(f"用标准库 venv 建环境（解释器：{base}）")
    if venv_python.exists() and not _has_pip(venv_python):
        # 没有 pip 的虚拟环境（例如由别的工具创建）无法装依赖，必须重建
        log("现有 .venv 没有 pip，重建为标准 venv")
        shutil.rmtree(VENV_DIR)
    if not venv_python.exists():
        run([base, "-m", "venv", str(VENV_DIR)])
    run([str(venv_python), "-m", "pip", "install", "--upgrade", "pip"])
    run([str(venv_python), "-m", "pip", "install", "-r", str(REQUIREMENTS)])
    return venv_python


def main() -> int:
    parser = argparse.ArgumentParser(description="准备 audio-make 运行环境")
    parser.add_argument(
        "--python",
        default="3.12",
        help="优先使用的 Python 版本（默认 3.12）；按 python<版本> → python3.12/3.13/3.14 → python3 顺序找 >= 3.12 的解释器",
    )
    parser.add_argument("--skip-soundfont", action="store_true", help="不下载 GM 音色库")
    parser.add_argument("--force-soundfont", action="store_true", help="强制重新下载音色库")
    parser.add_argument("--force-venv", action="store_true", help="删除并重建虚拟环境")
    args = parser.parse_args()

    if sys.version_info < MIN_PYTHON:
        log(f"当前 python3 为 {sys.version.split()[0]}，仅用于引导；实际依赖装在 {VENV_DIR}")

    venv_python = create_venv(args.python, args.force_venv)
    log(f"虚拟环境就绪：{venv_python}")

    if args.skip_soundfont:
        log("已跳过音色库下载；渲染 WAV 前请确保 assets/soundfonts/basic/GeneralUser-GS.sf2 存在（进阶库在 advanced/），或设置 MSP_SOUNDFONT")
    else:
        download_soundfont(SOUNDFONT_LOCAL, force=args.force_soundfont)

    print("\n下一步：运行环境自检")
    print(f"  {venv_python} {SKILL_DIR / 'scripts' / 'env_check.py'}")
    return 0


if __name__ == "__main__":
    os.environ.setdefault("MSP_BOOTSTRAPPED", "0")
    raise SystemExit(main())
