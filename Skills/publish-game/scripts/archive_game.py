#!/usr/bin/env python3
"""Move the complete working project into Templates/product after publication."""

import argparse
from contextlib import ExitStack
from datetime import datetime, timezone
from pathlib import Path
import sys
import uuid

from publish_game import (
    ICON_FILENAMES,
    MARKER,
    find_project,
    is_game_slug,
    json_bytes,
    publication_lock,
    read_product_index,
    read_release_record,
    require_new_game,
    require_unused_path,
    write_atomic,
)


def archive(workspace, slug, game_id):
    with publication_lock(workspace):
        find_project(workspace)
        project = workspace / 'project'
        marker = workspace / 'GameService/apps' / slug / MARKER
        record, deployment = read_release_record(workspace, slug)
        if deployment.get('gameId') != game_id:
            raise ValueError(f'游戏 ID 与发布记录不匹配：{slug}')
        for filename in ICON_FILENAMES:
            icon = workspace / 'GameService/icons' / slug / filename
            if icon.is_symlink() or not icon.is_file():
                raise ValueError(f'请先安装本次发布的图标：{icon}')

        product = workspace / 'Templates/product'
        product.mkdir(parents=True, exist_ok=True)
        destination = product / slug
        index_path = product / 'index.json'
        index = read_product_index(index_path)
        require_new_game(index, slug, game_id)
        require_unused_path(destination)
        original_index = index_path.read_bytes() if index_path.exists() else None
        pending = record != marker
        if pending:
            require_unused_path(marker)
        elif not deployment.get('publishedAt'):
            raise ValueError(f'发布记录缺少发布时间：{marker}')
        index[game_id] = slug

        with ExitStack() as rollback:
            project.rename(destination)
            rollback.callback(destination.rename, project)
            write_atomic(index_path, json_bytes(index))
            if original_index is None:
                rollback.callback(index_path.unlink)
            else:
                rollback.callback(write_atomic, index_path, original_index)

            if pending:
                archived_record = destination / MARKER
                original_record = archived_record.read_bytes()
                now = datetime.now(timezone.utc).isoformat(timespec='milliseconds')
                deployment['publishedAt'] = now.replace('+00:00', 'Z')
                write_atomic(archived_record, json_bytes(deployment))
                rollback.callback(write_atomic, archived_record, original_record)
                archived_record.rename(marker)
            rollback.pop_all()
    return destination


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('slug', help='游戏发布时使用的目录名')
    parser.add_argument('--game-id', required=True, type=uuid.UUID, help='第一步为本次发布生成的 UUID')
    parser.add_argument('--workspace', type=Path, default=Path.cwd(), help='工作区路径，默认为当前目录')
    args = parser.parse_args()
    if not is_game_slug(args.slug):
        parser.error('归档时须使用有效的游戏发布目录名。')
    game_id = str(args.game_id)
    try:
        destination = archive(args.workspace.resolve(), args.slug, game_id)
    except (OSError, ValueError, RuntimeError) as error:
        print(f'工程归档失败：{error}', file=sys.stderr)
        return 1
    print(f'已归档：{destination}')
    print(f'gameId：{game_id}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
