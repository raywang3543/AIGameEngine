#!/usr/bin/env bash
set -euo pipefail

build_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
app_name="樱花游戏.app"
applications_dir="$HOME/Applications"

cd "$build_dir/../project"
FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}" \
    flutter build macos --release

release_app="$PWD/build/macos/Build/Products/Release/$app_name"
bundle_id() {
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist"
}
release_id="$(bundle_id "$release_app")"

copy_release() (
    parent="$1"
    target="$parent/$app_name"
    mkdir -p "$parent"
    if [[ -L "$target" || ( -e "$target" && "$(bundle_id "$target")" != "$release_id" ) ]]; then
        printf 'An unrelated item already exists at %s\n' "$target" >&2
        exit 1
    fi

    stage="$(mktemp -d "$parent/.macos-release.XXXXXX")"
    cleanup() {
        if [[ -d "$stage/previous" && ! -e "$target" ]]; then
            mv "$stage/previous" "$target" || return 1
        fi
        rm -rf -- "$stage"
    }
    trap cleanup EXIT
    ditto "$release_app" "$stage/$app_name"
    codesign --verify --deep --strict "$stage/$app_name"
    if [[ -d "$target" ]]; then
        mv "$target" "$stage/previous"
    fi
    mv "$stage/$app_name" "$target"
)

copy_release "$build_dir"
copy_release "$applications_dir"
printf 'Release app: %s\nInstalled app: %s\n' "$build_dir/$app_name" "$applications_dir/$app_name"
