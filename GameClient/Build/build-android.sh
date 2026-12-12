#!/usr/bin/env bash
set -euo pipefail

build_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$build_dir/../project"

if ! command -v flutter >/dev/null 2>&1; then
    printf 'Flutter was not found on PATH.\n' >&2
    exit 1
fi

if [[ ! -r "$build_dir/key.properties" ]]; then
    printf 'Missing or unreadable signing configuration: %s\n' "$build_dir/key.properties" >&2
    exit 1
fi

cd "$project_dir"
FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}" \
    flutter build apk --release

apk="$build_dir/app-release.apk"
temp_apk="$(mktemp "$build_dir/.app-release.apk.XXXXXX")"
trap 'rm -f -- "$temp_apk"' EXIT
cp -- build/app/outputs/flutter-apk/app-release.apk "$temp_apk"
chmod 644 "$temp_apk"
mv -f -- "$temp_apk" "$apk"
printf 'Release APK: %s\n' "$apk"
