#!/usr/bin/env python3
"""Remove one game from the portal, its source archive, and the product index."""

import argparse
from contextlib import ExitStack
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile

from publish_game import MARKER, json_bytes, publication_lock, read_metadata, read_product_index, write_atomic


class GameMissing(Exception):
    pass


class DeleteConflict(Exception):
    pass


def game_directory(root, slug):
    if root.resolve() != root:
        raise DeleteConflict('游戏目录的上级路径已被替换，请检查后重试。')
    candidate = root / slug
    if candidate.is_symlink():
        raise DeleteConflict('游戏目录是符号链接，请检查后重试。')
    if not candidate.exists():
        return None
    if not candidate.is_dir() or not any(entry.name == slug for entry in root.iterdir()):
        raise DeleteConflict('游戏目录与发布名称不匹配，请检查后重试。')
    return candidate


def delete_game(workspace, slug, game_id, index_page):
    if not slug or slug.startswith('.') or any(char in slug for char in ('/', '\\', '\0')):
        raise GameMissing('找不到该游戏。')

    apps = workspace / 'GameService/apps'
    icons = workspace / 'GameService/icons'
    product = workspace / 'Templates/product'
    index_path = product / 'index.json'
    staged = []

    with publication_lock(workspace):
        app = game_directory(apps, slug)
        if app is None:
            raise GameMissing('该游戏已移除，请刷新页面。')
        entry = app / index_page
        if entry.is_symlink() or not entry.is_file():
            raise GameMissing('该游戏已移除，请刷新页面。')

        marker = app / MARKER
        if marker.is_symlink():
            raise DeleteConflict('发布记录是符号链接，请检查后重试。')
        current_id = read_metadata(marker).get('gameId', '') if marker.exists() else ''
        if not isinstance(current_id, str) or not re.fullmatch(r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}', current_id, re.I):
            current_id = ''
        if current_id != game_id:
            raise DeleteConflict('该游戏的发布记录已更新，请刷新页面再试。')

        archive = game_directory(product, slug)
        # The shared portal icons are also used by games without custom artwork.
        artwork = None if slug.casefold() == 'site' else game_directory(icons, slug)
        index = read_product_index(index_path)
        registered = index.get(game_id) if game_id else None
        if registered is not None and registered != slug:
            raise DeleteConflict('该游戏的索引记录与目录不一致，请检查后重试。')
        remaining = {key: value for key, value in index.items() if value != slug}

        with ExitStack() as rollback:
            for directory in (app, artwork, archive):
                if directory is None:
                    continue
                holding = Path(tempfile.mkdtemp(prefix='.delete-game-', dir=directory.parent))
                rollback.callback(holding.rmdir)
                parked = holding / directory.name
                directory.rename(parked)
                rollback.callback(parked.rename, directory)
                staged.append(holding)
            if remaining != index:
                write_atomic(index_path, json_bytes(remaining))
            rollback.pop_all()

    cleanup_pending = False
    for holding in staged:
        try:
            shutil.rmtree(holding)
        except OSError as error:
            print(f'无法清理已移出的游戏文件：{error}', file=sys.stderr)
            cleanup_pending = True
    return {'cleanupPending': cleanup_pending}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--workspace', required=True, type=Path)
    parser.add_argument('--slug', required=True)
    parser.add_argument('--game-id', required=True)
    parser.add_argument('--index-page', default='index.html')
    args = parser.parse_args()
    try:
        result = delete_game(args.workspace.resolve(), args.slug, args.game_id, args.index_page)
    except GameMissing as error:
        result = {'status': 404, 'error': str(error)}
    except DeleteConflict as error:
        result = {'status': 409, 'error': str(error)}
    except RuntimeError as error:
        print(error, file=sys.stderr)
        result = {'status': 409, 'error': '游戏库正在发布或归档，请稍后重试。'}
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        result = {'status': 500, 'error': '删除未完成，请检查游戏目录和索引后重试。'}
    print(json.dumps(result, ensure_ascii=False))


if __name__ == '__main__':
    main()
