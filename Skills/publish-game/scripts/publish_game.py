#!/usr/bin/env python3
"""Build and publish a local Flutter game to GameService."""

import argparse
from contextlib import ExitStack, contextmanager
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from uuid import UUID

from web_metadata import set_web_metadata


MARKER = '.build-deployment.json'
GAME_TYPES = ('2d', '3d')
ICON_FILENAMES = ('icon.png', 'icon.webp')


def is_game_slug(slug):
    return bool(re.fullmatch(r'[a-z][a-z0-9-]*', slug)) and slug != 'icons'


def read_metadata(path):
    try:
        value = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        raise ValueError(f'无法读取元数据：{path}') from error
    if not isinstance(value, dict):
        raise ValueError(f'元数据必须是 JSON 对象：{path}')
    return value


def read_product_index(path):
    if path.is_symlink():
        raise ValueError(f'归档索引不能是符号链接：{path}')
    return read_metadata(path) if path.exists() else {}


def require_new_game(index, slug, game_id):
    if slug in index.values():
        raise ValueError(f'slug 已登记：{slug}')
    if any(registered.lower() == game_id for registered in index):
        raise ValueError(f'游戏 ID 已登记：{game_id}')


def require_unused_path(path):
    if path.exists() or path.is_symlink():
        raise ValueError(f'目标路径已占用：{path}')


def require_available_release(workspace, slug, game_id):
    product = workspace / 'Templates/product'
    require_new_game(read_product_index(product / 'index.json'), slug, game_id)
    for root in (workspace / 'GameService/apps', workspace / 'GameService/icons', product):
        require_unused_path(root / slug)


def write_atomic(path, content):
    with tempfile.TemporaryDirectory(prefix='.publish-write-', dir=path.parent) as temporary:
        staged = Path(temporary) / path.name
        staged.write_bytes(content)
        if path.exists():
            staged.chmod(stat.S_IMODE(path.stat().st_mode))
        staged.replace(path)


def json_bytes(data):
    return (json.dumps(data, indent=2, ensure_ascii=False) + '\n').encode('utf-8')


def find_project(workspace):
    project = workspace / 'project'
    if project.is_symlink():
        raise ValueError(f'工作工程不能是符号链接：{project}')
    app = project / 'game'
    legacy = not (app / 'pubspec.yaml').is_file()
    if legacy:
        app = project / 'apps/game'
        if not (project / 'pubspec.yaml').is_file() or not (app / 'pubspec.yaml').is_file():
            raise ValueError('未找到 Flutter 游戏工程，请先使用 create-game 技能创建 project/game。')

    return app, legacy


def read_deployment_file(record, slug):
    if record.is_symlink() or not record.is_file():
        raise ValueError(f'缺少有效的发布记录：{record}')
    metadata = read_metadata(record)
    if metadata.get('name') != slug:
        raise ValueError(f'发布记录中的 slug 不匹配：{record}')
    return metadata


def read_release_record(workspace, slug):
    destination = workspace / 'GameService/apps' / slug
    if destination.is_symlink() or not (destination / 'index.html').is_file():
        raise ValueError(f'没有可用的发布产物：{destination}')
    draft = workspace / 'project' / MARKER
    published = destination / MARKER
    record = draft if draft.exists() or draft.is_symlink() else published
    return record, read_deployment_file(record, slug)


def lock_publication(lock):
    try:
        if os.name == 'nt':
            import msvcrt
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError as error:
        raise RuntimeError(f'无法取得发布锁，可能已有发布任务在运行：{error}') from error


@contextmanager
def publication_lock(workspace):
    lock_path = workspace / '.codex/publish-game.lock'
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open('a+b') as lock:
        lock_publication(lock)
        yield


def run(command, directory):
    print(f'执行：{" ".join(command)}', flush=True)
    subprocess.run(command, cwd=directory, stdin=subprocess.DEVNULL, check=True)


def publish(workspace, slug):
    if shutil.which('flutter') is None:
        raise ValueError('未找到 flutter 命令，请把 Flutter SDK 加入 PATH。')
    apps = workspace / 'GameService/apps'
    destination = apps / slug
    with publication_lock(workspace):
        app, legacy = find_project(workspace)
        record = workspace / 'project' / MARKER
        metadata = read_deployment_file(record, slug)
        kind = metadata.get('type')
        if kind not in GAME_TYPES:
            raise ValueError(f'发布记录中的类型须为 2d 或 3d：{record}')
        for field in ('title', 'description', 'gameId'):
            value = metadata.get(field)
            if not isinstance(value, str) or not value.strip():
                raise ValueError(f'发布记录缺少 {field}：{record}')
        game_id = str(UUID(metadata['gameId']))
        if game_id != metadata['gameId']:
            raise ValueError(f'发布记录中的游戏 ID 须为标准 UUID：{record}')
        require_available_release(workspace, slug, game_id)
        if legacy:
            prepare = Path(__file__).resolve().parents[2] / 'implement-game/scripts/prepare_config.py'
            run([sys.executable, str(prepare), '--project', str(workspace / 'project')], workspace)

        apps.mkdir(parents=True, exist_ok=True)
        staging_dir = tempfile.TemporaryDirectory(prefix=f'.{slug}-staging-', dir=apps)
        with staging_dir as staging, ExitStack() as rollback:
            source_index = app / 'web/index.html'
            if source_index.is_symlink():
                raise ValueError(f'Web 入口不能是符号链接：{source_index}')
            original = source_index.read_bytes()
            updated = set_web_metadata(original.decode('utf-8'), metadata['title'],
                                       metadata['description']).encode('utf-8')
            if updated != original:
                write_atomic(source_index, updated)
                rollback.callback(write_atomic, source_index, original)

            output = Path(staging) / 'web'
            base_href = f'/{slug}/'
            command = ['flutter', 'build', 'web', '--release', '--base-href', base_href,
                       '--no-web-resources-cdn', '--output', str(output),
                       '--dart-define', f'GAME_DIMENSION={kind}']
            run(command, app)
            index = output / 'index.html'
            if not index.is_file() or f'<base href="{base_href}">' not in index.read_text(encoding='utf-8'):
                raise RuntimeError('构建产物缺少 index.html 或 Web base-href 与发布目录不匹配。')

            (output / MARKER).unlink(missing_ok=True)
            (output / '.last_build_id').unlink(missing_ok=True)
            require_unused_path(destination)
            output.rename(destination)
            rollback.pop_all()
    return destination


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('slug', help='本次发布的游戏 URL 子目录')
    parser.add_argument('--workspace', type=Path, default=Path.cwd(), help='工作区路径，默认为当前目录')
    args = parser.parse_args()
    if not is_game_slug(args.slug):
        parser.error('游戏目录名须以小写字母开头，只含小写字母、数字或连字符，并避开保留路径 icons。')
    try:
        destination = publish(args.workspace.resolve(), args.slug)
    except subprocess.CalledProcessError as error:
        print(f'构建准备或编译失败，未更新发布目录（退出码 {error.returncode}）。', file=sys.stderr)
        return error.returncode if error.returncode > 0 else 1
    except (OSError, ValueError, RuntimeError) as error:
        print(f'发布失败：{error}', file=sys.stderr)
        return 1
    print(f'已发布：{destination}')
    print(f'GameService 地址：http://localhost:9000/{args.slug}/')
    return 0


if __name__ == '__main__':
    sys.exit(main())
