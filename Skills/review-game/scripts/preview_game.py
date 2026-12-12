#!/usr/bin/env python3
"""构建 Flutter Web 游戏并启动本机试玩。"""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib.request import urlopen


WORKSPACE = Path(__file__).resolve().parents[3]
HOST = '127.0.0.1'


def web_path(base_href):
    if not re.fullmatch(r'/(?:[a-zA-Z0-9_.~-]+/)*', base_href):
        raise ValueError('试玩路径应以 / 开头和结尾，目录名只能含字母、数字、点、下划线、波浪号和连字符。')
    parts = base_href.strip('/').split('/')
    if '.' in parts or '..' in parts:
        raise ValueError('试玩路径不能包含 . 或 .. 目录。')
    return Path(*parts)


def build_web(app, base_href, output):
    command = ['flutter', 'build', 'web', '--release', '--no-web-resources-cdn',
               '--base-href', base_href, '--output', str(output)]
    manifest = app.parent / 'plans/manifest.json'
    if manifest.is_file():
        plan = json.loads(manifest.read_text(encoding='utf-8'))
        if not isinstance(plan, dict):
            raise ValueError(f'策划清单必须为 JSON 对象 {manifest}')
        dimension = plan.get('dimension')
        if dimension is not None:
            if dimension not in ('2d', '3d'):
                raise ValueError(f'策划清单的 dimension 必须为 2d 或 3d {manifest}')
            command.extend(['--dart-define', f'GAME_DIMENSION={dimension}'])

    subprocess.run(command, cwd=app, stdin=subprocess.DEVNULL, check=True)
    index = output / 'index.html'
    if not index.is_file() or f'<base href="{base_href}">' not in index.read_text(encoding='utf-8'):
        raise RuntimeError(f'构建产物缺少入口或 base-href 不匹配 {index}')


def start_preview(web_root, base_href, log_path):
    command = [sys.executable, '-u', '-m', 'http.server', '0', '--bind', HOST,
               '--directory', str(web_root)]
    with log_path.open('wb') as log:
        process = subprocess.Popen(command, cwd=web_root, stdin=subprocess.DEVNULL,
                                   stdout=log, stderr=subprocess.STDOUT, start_new_session=True)

    try:
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and process.poll() is None:
            with log_path.open(encoding='utf-8') as log:
                startup = re.match(rf'Serving HTTP on {re.escape(HOST)} port (\d+) ', log.readline())
            if startup:
                url = f'http://{HOST}:{startup[1]}{base_href}'
                with urlopen(url, timeout=5) as response:
                    if response.status != 200:
                        raise RuntimeError(f'试玩入口返回 HTTP {response.status}')
                return url, process.pid
            time.sleep(0.1)
        raise RuntimeError(f'试玩服务启动失败，请查看 {log_path}')
    except BaseException:
        process.terminate()
        process.wait()
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', type=Path, default=WORKSPACE / 'project',
                        help='游戏工程根目录，默认为 project/')
    parser.add_argument('--base-href', default='/', help='浏览器入口路径，例如 /my-game/')
    args = parser.parse_args()

    try:
        relative_path = web_path(args.base_href)
        app = args.project.resolve() / 'game'
        if not (app / 'pubspec.yaml').is_file():
            raise ValueError(f'未找到 Flutter 游戏工程 {app / "pubspec.yaml"}')
        previews = WORKSPACE / 'Tools/Agent/review-game'
        previews.mkdir(parents=True, exist_ok=True)
        run_dir = Path(tempfile.mkdtemp(prefix='preview-', dir=previews))
        web_root = run_dir / 'web'
        build_web(app, args.base_href, web_root / relative_path)
        log_path = run_dir / 'server.log'
        url, pid = start_preview(web_root, args.base_href, log_path)
    except FileNotFoundError as error:
        print(f'试玩准备失败，缺少文件或命令 {error.filename}', file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        print(f'Flutter Web 构建失败，退出码 {error.returncode}', file=sys.stderr)
        return 1
    except (OSError, ValueError, RuntimeError) as error:
        print(f'试玩启动失败 {error}', file=sys.stderr)
        return 1

    print(f'试玩服务 PID {pid}，日志 {log_path}')
    print(f'[浏览器试玩]({url})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
