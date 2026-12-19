#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
expected="$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)"
build="$(plutil -extract CFBundleVersion raw -o - Packaging/Info.plist)"
dmg="${1:-dist/zOrbit-$expected.dmg}"
if [[ -e "$dmg.sha256" ]]; then
    (cd "$(dirname "$dmg")" && shasum -a 256 -c "$(basename "$dmg").sha256")
fi
hdiutil verify "$dmg" >/dev/null
codesign --verify --strict "$dmg"
mkdir -p .build
tmp="$(mktemp -d "$PWD/.build/inspect.XXXXXX")"
mount="$tmp/volume"
mkdir "$mount"
mounted=0
cleanup() {
    if [[ "$mounted" == 1 ]]; then
        hdiutil detach "$mount" >/dev/null || return 1
    fi
    rmdir "$mount" "$tmp"
}
trap cleanup EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg"
mounted=1
app="$mount/zOrbit.app"
test -f "$mount/.DS_Store"
test -s "$mount/.background.tiff"
if [[ -x .build/dmg-tools/bin/python ]]; then
    .build/dmg-tools/bin/python - "$mount" <<'PY'
from pathlib import Path
import sys
from ds_store import DSStore

with DSStore.open(str(Path(sys.argv[1]) / ".DS_Store"), "r") as db:
    assert db["zOrbit.app"]["Iloc"] == (157, 177)
    assert db["Applications"]["Iloc"] == (471, 177)
    assert db["."]["icvp"]["iconSize"] == 112
    assert db["."]["icvp"]["backgroundType"] == 2
PY
fi
test -d "$app"
test -L "$mount/Applications"
test "$(readlink "$mount/Applications")" == /Applications
plutil -lint "$app/Contents/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" == studio.z08.zorbit
test "$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")" == "$expected"
test "$(plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")" == "$build"
test -s "$app/Contents/Resources/zOrbit.icns"
codesign --verify --strict --deep --all-architectures "$app"
archs="$(lipo -archs "$app/Contents/MacOS/zOrbit")"
for arch in arm64 x86_64; do
    lipo "$app/Contents/MacOS/zOrbit" -verify_arch "$arch"
done
if [[ "${ZORBIT_COMPARE_APP:-0}" == 1 || ( $# == 0 && -d zOrbit.app ) ]]; then
    diff -qr zOrbit.app "$app"
fi
if [[ "${REQUIRE_NOTARIZATION:-0}" == 1 ]]; then
    if LC_ALL=C grep -aFq '/Users/' "$app/Contents/MacOS/zOrbit"; then
        echo "Local home directory found in the distributed executable." >&2
        exit 1
    fi
    for artifact in "$app" "$dmg"; do
        codesign --verify --strict --all-architectures \
            -R '=anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$artifact"
        codesign -dvvv "$artifact" 2>&1 | grep '^Timestamp='
        xcrun stapler validate "$artifact"
    done
    spctl --assess --type execute --verbose=2 "$app"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
fi
echo "Verified zOrbit $expected ($archs), signatures, Finder layout and installation shortcut."
