#!/bin/bash
# Exercise app selection, native windows or a simulated desktop sidebar.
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
if [[ "${1:-}" == --windows ]]; then
    executable=.build/WindowCheck
    sources=(Sources/zOrbit/ApplicationWindows.swift Tests/Integration/Windows.swift)
elif [[ "${1:-}" == --sessions ]]; then
    executable=.build/SessionCheck
    sources=(Sources/zOrbit/ApplicationSessions.swift Tests/Integration/Sessions.swift)
else
    executable=.build/WorkspaceCheck
    sources=(Sources/zOrbit/ApplicationList.swift Tests/Integration/Workspace.swift)
fi
swiftc -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macos14.0" \
    -I "$bin" -I "$bin/Modules" "${objects[@]}" \
    "${sources[@]}" -o "$executable"
"$executable"
