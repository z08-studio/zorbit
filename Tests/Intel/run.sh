#!/bin/bash
# Optional Intel validation on Apple silicon with an existing Rosetta installation.
set -euo pipefail
cd "$(dirname "$0")/../.."
scratch="$PWD/.build/translated-validation"
dev="$(xcode-select -p)/Platforms/MacOSX.platform/Developer"
args=(-c release --arch x86_64 --scratch-path "$scratch")
swift build --build-tests -Xswiftc -enable-testing "${args[@]}"
products="$(swift build "${args[@]}" --show-bin-path)"
host="$scratch/IntelTestHost"
swiftc -parse-as-library -target x86_64-apple-macosx14.0 \
    -F "$dev/Library/Frameworks" -L "$dev/usr/lib" \
    -Xlinker -rpath -Xlinker "$dev/Library/Frameworks" \
    -Xlinker -rpath -Xlinker "$dev/usr/lib" Tests/Intel/TestMain.swift -o "$host"
for bundle in "$products"/*.xctest; do
    test -d "$bundle"
    ORBIT_TEST_BUNDLE="$bundle" arch -x86_64 "$host"
done
