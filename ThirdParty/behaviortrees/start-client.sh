#!/usr/bin/env bash
set -euo pipefail

CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

client=./apps/editor-desktop
if [[ ! -x "$client/node_modules/.bin/electron" ]]; then
  pnpm install --frozen-lockfile
fi

if [[ ! -f "$client/dist/web/index.html" ]]; then
  pnpm --filter @behaviortrees/editor-desktop build
fi

exec "$client/node_modules/.bin/electron" "$client" "$@"
