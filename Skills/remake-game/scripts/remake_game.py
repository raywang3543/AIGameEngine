#!/usr/bin/env python3
"""Restore an archived game directory to project/ by gameId."""

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory


def find_archive(workspace, game_id):
    product = workspace / 'Templates/product'
    index_path = product / 'index.json'
    index = json.loads(index_path.read_text(encoding='utf-8'))
    name = next((name for key, name in index.items() if key.lower() == game_id), None)
    if name is None:
        raise ValueError(f'归档索引中没有登记 gameId {game_id}：{index_path}')
    return product / name


@contextmanager
def working_project_lock(workspace):
    # Publishing and archiving use the same lock when accessing project/.
    path = workspace / '.codex/publish-game.lock'
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('a+b') as lock:
        try:
            if os.name == 'nt':
                import msvcrt
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            raise RuntimeError(f'工作工程正在发布或恢复，无法取得锁：{error}') from error
        yield


def restore(workspace, game_id):
    project = workspace / 'project'
    with working_project_lock(workspace):
        archive = find_archive(workspace, game_id)
        with TemporaryDirectory(prefix='.remake-game-', dir=workspace) as staging:
            copied_project = Path(staging) / 'project'
            shutil.copytree(archive, copied_project, symlinks=True)
            if project.is_symlink():
                project.unlink()
            elif project.exists():
                shutil.rmtree(project)
            copied_project.rename(project)
    return archive, project


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('game_id', help='原作的 gameId')
    parser.add_argument('--workspace', type=Path, default=Path.cwd(), help='工作区路径，默认为当前目录')
    args = parser.parse_args()
    game_id = args.game_id.strip().lower()
    try:
        archive, project = restore(args.workspace.resolve(), game_id)
    except (OSError, RuntimeError, ValueError) as error:
        print(f'重做工程恢复失败：{error}', file=sys.stderr)
        return 1

    print(f'原作 gameId：{game_id}')
    print(f'原作归档：{archive}')
    print(f'工作工程：{project}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
