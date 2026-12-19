#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/zOrbit.app"
dmgbuild="$PWD/.build/dmg-tools/bin/dmgbuild"
if [[ ! -x "$dmgbuild" ]]; then
    echo 'Run make dmg-tools to set up the optional disk-image tools.' >&2
    exit 64
fi
codesign --verify --deep --strict "$app"
version="$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")"
output="${ZORBIT_OUTPUT:-$PWD/dist}"
mkdir -p "$output"
stage="$(mktemp -d "$output/.installer.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
swift build -c release --product OrbitStudio
bin="$(swift build -c release --show-bin-path)"
"$bin/OrbitStudio" installer "$stage"
file="zOrbit-$version.dmg"
"$dmgbuild" -s Packaging/dmg-settings.py -D "app=$app" -D "art=$stage/Horizon.png" \
    zOrbit "$stage/$file"
timestamp=--timestamp=none
if [[ "${ZORBIT_DISTRIBUTION:-0}" == 1 ]]; then
    : "${CODE_SIGN_IDENTITY:?Set your Developer ID Application identity}"
    timestamp=--timestamp
fi
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" "$timestamp" \
    --identifier studio.z08.zorbit.installer "$stage/$file"
ZORBIT_COMPARE_APP=1 Scripts/verify.sh "$stage/$file"
mv -f "$stage/$file" "$output/$file"
(cd "$output" && shasum -a 256 "$file" > "$file.sha256")
echo "Installer: $output/$file"
