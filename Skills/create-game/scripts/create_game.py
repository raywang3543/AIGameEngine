#!/usr/bin/env python3
"""重建工作区的 project 目录，并复制 game 模板。"""

import argparse
from pathlib import Path
import shutil


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, default=Path.cwd())
    workspace = parser.parse_args().workspace.resolve()
    source = workspace / "Templates/project/game"
    project = workspace / "project"

    if not source.is_dir():
        parser.error(f"找不到模板目录：{source}")
    if project.is_symlink():
        project.unlink()
    elif project.exists():
        shutil.rmtree(project)
    project.mkdir()
    shutil.copytree(source, project / "game", symlinks=True)
    print(project / "game")


if __name__ == "__main__":
    main()
