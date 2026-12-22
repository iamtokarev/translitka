#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(pwd -P)"
build="$root/.build/translitka"
service="$HOME/Library/Services/TranslitkaDev.service"
contents="$service/Contents"
register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

compile() {
  mkdir -p "$build"
  xcrun swiftc -target arm64-apple-macosx14.0 -module-cache-path "$build/modules" "$@"
}

stop() {
  if [[ ! -e "$service" && ! -L "$service" ]]; then return; fi
  if [[ -L "$service" || ! -f "$contents/Resources/checkout.txt" ||
        "$(cat "$contents/Resources/checkout.txt")" != "$root" ]]; then
    echo "Another checkout or app owns $service. Leaving it in place." >&2
    exit 1
  fi
  compile scripts/Stop.swift -o "$build/stop"
  "$build/stop" "$service"
  "$register" -u "$service" || true
  rm -rf "$service"
  /System/Library/CoreServices/pbs -update
}

case "$1" in
  dev|check)
    plutil -lint macos/Info.plist
    compile macos/Core.swift macos/Worker.swift macos/main.swift -o "$build/TranslitkaDev"
    if [[ "$1" == check ]]; then
      compile macos/Core.swift macos/Worker.swift macos/Tests/main.swift -o "$build/tests"
      "$build/tests"
      exit
    fi
    stop
    mkdir -p "$contents/MacOS" "$contents/Resources"
    cp macos/Info.plist "$contents/"
    cp "$build/TranslitkaDev" "$contents/MacOS/"
    printf %s "$root" > "$contents/Resources/checkout.txt"
    codesign --force --sign - "$service"
    "$register" -f "$service"
    /System/Library/CoreServices/pbs -update
    open -g "$service"
    echo "translitka • Select text and press Control–Option–Command–T"
    ;;
  stop) stop ;;
  *) exit 2 ;;
esac
