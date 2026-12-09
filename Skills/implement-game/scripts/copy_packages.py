#!/usr/bin/env python3
"""Copy selected Flutter package templates into missing local package paths."""

import argparse
from contextlib import ExitStack
from pathlib import Path
import re
import shutil
import sys
from tempfile import TemporaryDirectory

# Share the workspace lock used when archiving or restoring project/.
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "remake-game/scripts"))
from remake_game import working_project_lock

IGNORE = shutil.ignore_patterns(
    ".git", ".DS_Store", ".dart_tool", ".flutter-plugins", ".flutter-plugins-dependencies",
    "build", "coverage", "pubspec.lock",
)


def read_plugin_directories(plan):
    lines = iter(plan.read_text(encoding="utf-8").splitlines())
    for line in lines:
        if line.strip().lstrip("|").split("|", 1)[0].strip() == "包名":
            break
    else:
        return

    next(lines, None)  # Markdown table separator
    for line in lines:
        line = line.strip()
        if not line.startswith("|"):
            break
        package_cell = re.split(r"(?<!\\)\|", line[1:], maxsplit=1)[0]
        directory = re.search(r"(?:^|[（(\s])目录\s*[:：]?\s*`?([A-Za-z0-9_./-]+)`?(?=$|[\s）)])", package_cell)
        if directory:
            yield directory[1]


def package_paths(directories):
    relative_paths = set()
    for directory in directories:
        relative = Path(directory)
        if relative.is_absolute() or not relative.parts or ".." in relative.parts:
            raise ValueError(f"需填写模板目录下的相对路径：{directory}")
        relative_paths.add(relative)

    return sorted(relative_paths, key=lambda path: (len(path.parts), path))


def copy_packages(workspace, dry_run):
    project = workspace / "project"
    if not project.is_dir() or project.is_symlink():
        raise ValueError(f"找不到本地游戏工程目录：{project}")
    plugin_plan = project / "plans/plugin-plan.md"
    templates = (workspace / "Templates/project/packages").resolve()
    packages = project / "packages"
    if packages.is_symlink() or (packages.exists() and not packages.is_dir()):
        raise ValueError(f"无效的插件存放目录：{packages}")

    installs = []
    for relative in package_paths(read_plugin_directories(plugin_plan)):
        source = templates / relative
        target = packages / relative
        if target.exists() or target.is_symlink():
            print(f"跳过已有插件 {target.relative_to(workspace)}")
            continue
        if target.resolve() != target:
            raise ValueError(f"插件目标路径经过符号链接：{target}")
        if not source.resolve().is_relative_to(templates) or not (source / "pubspec.yaml").is_file():
            raise ValueError(f"找不到有效的插件模板：{source}")
        if any(parent in target.parents for _, parent in installs):
            print(f"随父目录复制 {target.relative_to(workspace)}")
            continue
        print(f"{'计划' if dry_run else ''}复制 {relative} → {target.relative_to(workspace)}")
        installs.append((source, target))
    if dry_run or not installs:
        return

    packages.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix=".copy-packages-", dir=packages) as temporary:
        staging = Path(temporary)
        for source, target in installs:
            staged = staging / target.relative_to(packages)
            shutil.copytree(source, staged, symlinks=True, ignore=IGNORE)

        with ExitStack() as rollback:
            for _, target in installs:
                staged = staging / target.relative_to(packages)
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists() or target.is_symlink():
                    raise FileExistsError(f"复制期间目标路径已出现：{target}")
                staged.rename(target)
                rollback.callback(target.rename, staged)
            rollback.pop_all()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, default=Path.cwd(), help="工作区根目录，默认为当前目录")
    parser.add_argument("--dry-run", action="store_true", help="预览复制和跳过的结果")
    args = parser.parse_args()
    try:
        workspace = args.workspace.resolve()
        if args.dry_run:
            copy_packages(workspace, dry_run=True)
        else:
            with working_project_lock(workspace):
                copy_packages(workspace, dry_run=False)
    except (OSError, RuntimeError, ValueError) as error:
        parser.exit(1, f"插件复制失败：{error}\n")


if __name__ == "__main__":
    main()
