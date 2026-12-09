#!/bin/bash
set -euo pipefail

if [[ "${1:-}" == --help ]]; then
  printf 'Usage: %s [port]\nStart the local Behavior3 editor on port 7007 by default.\n' "$0"
  exit 0
fi

port="${1:-7007}"
if [[ $# -gt 1 || ! "$port" =~ ^[1-9][0-9]{0,4}$ ]] || (( port > 65535 )); then
  printf 'Usage: %s [port from 1 to 65535]\n' "$0" >&2
  exit 2
fi

editor="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
url="http://127.0.0.1:$port/"

if command -v curl >/dev/null &&
   example="$(curl --noproxy '*' --fail --silent --max-time 2 "${url}examples/enemy-patrol.json")" &&
   [[ "$example" == *'"enemy-patrol"'* && "$example" == *'"custom_nodes"'* ]]; then
  printf 'Behavior3 editor is already running at %s\n' "$url"
  exit 0
fi

if ! command -v node >/dev/null || [[ "$(node --version)" != v24.* ]] || ! command -v pnpm >/dev/null; then
  printf 'Install Node.js 24 and pnpm to start the Behavior3 editor.\n' >&2
  exit 1
fi

cd -- "$editor"
pnpm install --frozen-lockfile --prefer-offline
pnpm --filter behaviortrees build
printf 'Starting Behavior3 editor at %s\n' "$url"
exec pnpm --filter @behaviortrees/editor dev --host 127.0.0.1 --port "$port" --strictPort
