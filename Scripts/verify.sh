#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
expected="$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)"
build="$(plutil -extract CFBundleVersion raw -o - Packaging/Info.plist)"
package="${1:-dist/zOrbit-$expected.dmg}"
if [[ $# == 0 && ! -f "$package" && -f "dist/zOrbit-$expected-macOS.zip" ]]; then
    package="dist/zOrbit-$expected-macOS.zip"
fi
if [[ -e "$package.sha256" ]]; then
    name="$(basename "$package")"
    (cd "$(dirname "$package")" && shasum -a 256 "$name" | cmp - "$name.sha256")
fi
mkdir -p .build
tmp="$(mktemp -d "$PWD/.build/inspect.XXXXXX")"
mount="$tmp/volume"
mkdir "$mount"
mounted=0
cleanup() {
    if [[ "$mounted" == 1 ]]; then
        hdiutil detach "$mount" >/dev/null || return 1
    fi
    rm -rf "$tmp"
}
trap cleanup EXIT
app="$mount/zOrbit.app"
signed=("$app")
if [[ "$package" == *.zip ]]; then
    # ZIP archives carry the ticket in the app. Only ship the bundle itself.
    ditto -x -k "$package" "$mount"
    test "$(ls -A "$mount")" == zOrbit.app
    test ! -L "$app"
else
    hdiutil verify "$package" >/dev/null
    codesign --verify --strict "$package"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$package"
    mounted=1
    signed+=("$package")
    test -L "$mount/Applications"
    test "$(readlink "$mount/Applications")" == /Applications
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
fi
test -d "$app"
plutil -lint "$app/Contents/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" == studio.z08.zorbit
test "$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")" == "$expected"
test "$(plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")" == "$build"
test -s "$app/Contents/Resources/zOrbit.icns"
for sheet in Dawn InkPaper; do
    cmp "Sources/OrbitKit/Resources/$sheet.png" \
        "$app/Contents/Resources/zOrbit_OrbitKit.bundle/Contents/Resources/$sheet.png"
done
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
    for artifact in "${signed[@]}"; do
        codesign --verify --strict --all-architectures \
            -R '=anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$artifact"
        codesign -dvvv "$artifact" 2>&1 | grep '^Timestamp='
        xcrun stapler validate "$artifact"
    done
    spctl --assess --type execute --verbose=2 "$app"
    if [[ "$mounted" == 1 ]]; then
        spctl --assess --type open --context context:primary-signature --verbose=2 "$package"
    fi
fi
echo "Verified zOrbit $expected ($archs), signatures and package contents in $(basename "$package")."
