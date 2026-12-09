#!/usr/bin/env bash
set -euo pipefail

CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

if [[ ! -f dist/index.html ]]; then
  npm run build
fi

exec ./node_modules/.bin/electron electron/main.mjs "$@"
