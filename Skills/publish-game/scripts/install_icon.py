#!/usr/bin/env python3
"""Install the staged PNG and WebP icons for a published game."""

import argparse
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory

from publish_game import ICON_FILENAMES, is_game_slug, publication_lock, read_release_record, require_unused_path


def install_icon(workspace, slug, staged_icons):
    service = workspace / 'GameService'
    icons = service / 'icons'
    destination = icons / slug
    with publication_lock(workspace):
        read_release_record(workspace, slug)
        require_unused_path(destination)
        icons.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(prefix=f'.{slug}-icon-', dir=icons) as staging:
            ready = Path(staging) / 'ready'
            ready.mkdir()
            for filename in ICON_FILENAMES:
                source = staged_icons / filename
                if source.is_symlink() or not source.is_file():
                    raise ValueError(f'缺少验收后的图标文件：{source}')
                shutil.copyfile(source, ready / filename)
            require_unused_path(destination)
            ready.rename(destination)
    return destination


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('slug', help='游戏发布时使用的目录名')
    parser.add_argument('staged_icons', type=Path, help='第一步验收后的 PNG 和 WebP 所在目录')
    parser.add_argument('--workspace', type=Path, default=Path.cwd(), help='工作区路径，默认为当前目录')
    args = parser.parse_args()
    if not is_game_slug(args.slug):
        parser.error('安装图标时须使用有效的游戏发布目录名。')
    try:
        destination = install_icon(args.workspace.resolve(), args.slug, args.staged_icons)
    except (OSError, ValueError, RuntimeError) as error:
        print(f'图标安装失败：{error}', file=sys.stderr)
        return 1
    print(f'已安装图标：{destination}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
