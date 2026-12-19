#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
base="$PWD/.build/Fixtures"
mkdir -p "$base"
swiftc Tests/Integration/Fixture.swift -o "$base/Fixture" -O
swiftc Tests/Integration/Badge.swift -o "$base/Badge" -O
names=(Dune Tide)
if [[ "${1:-}" == --order ]]; then names+=(Pine Ember); fi
if [[ "${1:-}" == --roster ]]; then
    for ((i=3; i<=30; i++)); do names+=("$(printf 'Orbit%02d' "$i")"); done
fi
for name in "${names[@]}"; do
  dir="$base/$name.app/Contents"
  mkdir -p "$dir/MacOS" "$dir/Resources"
  cp "$base/Fixture" "$dir/MacOS/$name"
  lower="$(echo "$name" | tr '[:upper:]' '[:lower:]')"
  cat > "$dir/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>studio.z08.zorbit.test.$lower</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>$name</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
  "$base/Badge" "$name" "$base/$name.iconset"
  iconutil -c icns "$base/$name.iconset" -o "$dir/Resources/$name.icns"
  codesign -fs - "$base/$name.app"
done
