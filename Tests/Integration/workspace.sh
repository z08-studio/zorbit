#!/bin/bash
# Link the shipping list against in-process stand-ins, never the live workspace.
set -euo pipefail
cd "$(dirname "$0")/../.."
swift build -c release --target OrbitKit
bin="$(swift build -c release --show-bin-path)"
objects=()
for module in OrbitCore OrbitKit; do
    if [[ -f "$bin/$module.o" ]]; then
        objects+=("$bin/$module.o")
    else
        objects+=("$bin/$module.build/"*.swift.o)
    fi
done
swiftc -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macos14.0" \
    -I "$bin" -I "$bin/Modules" "${objects[@]}" \
    Sources/zOrbit/ApplicationList.swift Tests/Integration/Workspace.swift \
    -o .build/WorkspaceCheck
.build/WorkspaceCheck
