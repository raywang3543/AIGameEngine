#!/usr/bin/env python3
"""Create the deployment record for a new game before it is built."""

import argparse
from pathlib import Path
import sys
import uuid

from publish_game import (
    GAME_TYPES,
    MARKER,
    find_project,
    is_game_slug,
    json_bytes,
    publication_lock,
    read_metadata,
    require_available_release,
    require_unused_path,
    write_atomic,
)


def read_plan_metadata(path):
    manifest = read_metadata(path)
    metadata = {}
    for field, source in (('title', 'title'), ('description', 'originalDescription')):
        value = manifest.get(source)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f'{path} 中的 {source} 必须是非空字符串。')
        metadata[field] = value.strip()
    dimension = manifest.get('dimension')
    if dimension not in GAME_TYPES:
        raise ValueError(f'{path} 中的 dimension 必须为 2d 或 3d。')
    metadata['type'] = dimension
    return metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('slug', help='本次发布的游戏 URL 子目录')
    parser.add_argument('--game-id', required=True, type=uuid.UUID, help='本次发布的新 UUID')
    parser.add_argument('--workspace', type=Path, default=Path.cwd(), help='工作区路径，默认为当前目录')
    args = parser.parse_args()
    if not is_game_slug(args.slug):
        parser.error('游戏目录名须以小写字母开头，只含小写字母、数字或连字符，并避开保留路径 icons。')

    workspace = args.workspace.resolve()
    project = workspace / 'project'
    record = project / MARKER
    game_id = str(args.game_id)
    try:
        with publication_lock(workspace):
            _, legacy = find_project(workspace)
            require_available_release(workspace, args.slug, game_id)
            require_unused_path(record)
            metadata = {
                'name': args.slug,
                **read_plan_metadata(project / 'plans/manifest.json'),
                'gameId': game_id,
            }
            if legacy:
                metadata['framework'] = 'flame' if metadata['type'] == '2d' else 'flutter_scene'
            write_atomic(record, json_bytes(metadata))
    except (OSError, ValueError, RuntimeError) as error:
        print(f'发布信息创建失败：{error}', file=sys.stderr)
        return 1
    print(f'已创建发布记录：{record}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
