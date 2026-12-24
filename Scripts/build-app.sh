#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
case "$config" in debug|release) ;; *) echo "Use debug or release" >&2; exit 2;; esac
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/zOrbit.app"
resources="$app/Contents/Resources"
executable="$app/Contents/MacOS/zOrbit"
mkdir -p "$resources" "$app/Contents/MacOS"
swift build -c release --product OrbitStudio
studio="$(swift build -c release --show-bin-path)/OrbitStudio"
artwork="$(dirname "$studio")/zOrbit_OrbitKit.bundle"
ditto "$artwork" "$resources/zOrbit_OrbitKit.bundle"
"$studio" icons "$stage/zOrbit.iconset"
iconutil -c icns "$stage/zOrbit.iconset" -o "$resources/zOrbit.icns"
if [[ "${TEST_BUNDLE:-0}" == roster ]]; then
    scratch="$PWD/.build/roster"
    swift build -c "$config" --scratch-path "$scratch" -Xswiftc -DORBIT_ROSTER_TEST --product zOrbit
    bin="$(swift build -c "$config" --scratch-path "$scratch" --show-bin-path)"
    cp "$bin/zOrbit" "$executable"
elif [[ "${UNIVERSAL:-0}" == 1 ]]; then
    for arch in arm64 x86_64; do
        swift build -c "$config" --scratch-path "$PWD/.build/thin/$arch" --arch "$arch" --product zOrbit
        bin="$(swift build -c "$config" --scratch-path "$PWD/.build/thin/$arch" --arch "$arch" --show-bin-path)"
        cp "$bin/zOrbit" "$stage/zOrbit-$arch"
    done
    lipo -create "$stage/zOrbit-arm64" "$stage/zOrbit-x86_64" -output "$executable"
    architectures="$(lipo -archs "$executable")"
    for arch in arm64 x86_64; do
        [[ " $architectures " == *" $arch "* ]] || { echo "Missing $arch" >&2; exit 1; }
    done
else
    swift build -c "$config" --product zOrbit
    bin="$(swift build -c "$config" --show-bin-path)"
    cp "$bin/zOrbit" "$executable"
fi
chmod 755 "$executable"
if [[ "$config" == release ]]; then
    # The Swift linker can leave absolute source and object paths in the
    # Mach-O debug map, including in universal builds. Keep dSYMs in .build.
    xcrun strip -S "$executable"
    if LC_ALL=C grep -aFq '/Users/' "$executable"; then
        echo "Local home directory found in the release executable." >&2
        exit 1
    fi
fi
cp Packaging/Info.plist "$app/Contents/Info.plist"
# Isolate local integration builds from the release's preferences and permissions.
if [[ "${TEST_BUNDLE:-0}" == 1 || "${TEST_BUNDLE:-0}" == roster ]]; then
    plutil -replace CFBundleIdentifier -string studio.z08.zorbit.integration "$app/Contents/Info.plist"
    destination="$PWD/.build/Integration/zOrbit.app"
    mkdir -p "$PWD/.build/Integration"
else
    destination="$PWD/zOrbit.app"
fi
plutil -lint "$app/Contents/Info.plist"
timestamp=--timestamp=none
if [[ "${ZORBIT_DISTRIBUTION:-0}" == 1 ]]; then
    : "${CODE_SIGN_IDENTITY:?Set your Developer ID Application identity}"
    timestamp=--timestamp
fi
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" --options runtime "$timestamp" "$app"
codesign --verify --deep --strict "$app"
if [[ -e "$destination" ]]; then
    priorId="$(plutil -extract CFBundleIdentifier raw -o - "$destination/Contents/Info.plist")"
    currentId="$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")"
    if [[ "$priorId" != "$currentId" ]]; then echo "Different app at $destination" >&2; exit 1; fi
    if pgrep -f "^$destination/Contents/MacOS/zOrbit([[:space:]]|$)" >/dev/null; then
        echo "Quit this copy of zOrbit before rebuilding it." >&2; exit 1
    fi
    mv "$destination" "$stage/previous.app"
fi
if ! mv "$app" "$destination"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$destination"; fi
    exit 1
fi
echo "Built $destination"
