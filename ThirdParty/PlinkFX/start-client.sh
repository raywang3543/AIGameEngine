#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  printf '用法：%s [桌面音效链接]\n启动 PlinkFX 音效工作台客户端。\n' "$0"
  exit 0
fi

if (( $# > 1 )) || [[ $# -eq 1 && "$1" != plinkfx-workbench://editor/#sound=* ]]; then
  printf '请提供一个 plinkfx-workbench://editor/#sound= 开头的桌面音效链接。\n' >&2
  exit 2
fi

CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

if [[ "$(uname -s)" == "Darwin" ]]; then
  arch="$(uname -m)"
  [[ "$arch" != "x86_64" ]] || arch="x64"
  client="$PWD/out/desktop/PlinkFX-darwin-$arch/PlinkFX.app"
  if [[ -x "$client/Contents/MacOS/PlinkFX" ]]; then
    exec open -a "$client" "$@"
  fi
fi

if ! command -v node >/dev/null || ! command -v npm >/dev/null; then
  printf '从源码构建或启动客户端需要 Node.js 22.12+ 和 npm。\n' >&2
  exit 1
fi

if [[ ! -x node_modules/.bin/electron ]]; then
  npm ci
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  npm run desktop:package
  client="$PWD/out/desktop/PlinkFX-darwin-$(node -p 'process.arch')/PlinkFX.app"
  exec open -a "$client" "$@"
fi

exec npm run desktop:start -- "$@"
