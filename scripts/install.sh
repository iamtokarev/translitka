#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="$PWD/.build/translitka"
app="$HOME/Applications/translitka.app"
bundle_id=local.translitka.app
register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if [[ -L "$app" || ( -e "$app" && "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$bundle_id" ) ]]; then
  echo "Refusing to overwrite an unrelated app or link at $app" >&2
  exit 1
fi

mkdir -p "$HOME/Applications"
stage="$(mktemp -d "$HOME/Applications/.translitka-install.XXXXXXXX")"
trap 'if [[ ! -e "$stage/previous" ]]; then rm -rf "$stage"; fi' EXIT
ditto "$build/release/translitka.app" "$stage/translitka.app"
codesign --verify --deep --strict "$stage/translitka.app"
"$stage/translitka.app/Contents/MacOS/translitka" --self-test
xcrun swiftc -target arm64-apple-macosx14.0 -module-cache-path "$build/modules" scripts/Stop.swift -o "$build/stop"
bash scripts/service.sh stop
if [[ -d "$app" ]]; then
  "$build/stop" "$app" "$bundle_id"
  mv "$app" "$stage/previous"
fi

launch() {
  "$register" -f "$app" && /System/Library/CoreServices/pbs -update && open -g "$app"
}

if ! mv "$stage/translitka.app" "$app" || ! launch; then
  echo "Could not launch the new app." >&2
  if [[ -d "$stage/previous" ]]; then
    if [[ -e "$app" ]]; then mv "$app" "$stage/failed"; fi
    mv "$stage/previous" "$app"
    launch
  fi
  exit 1
fi
if [[ -d "$stage/previous" ]]; then rm -rf "$stage/previous"; fi
echo "Installed $app"
