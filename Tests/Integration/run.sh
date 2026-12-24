#!/bin/bash
# Use only on an idle test desktop. Tests switch between their own two Mac apps.
set -euo pipefail
cd "$(dirname "$0")/../.."
mode="${1:---extra}"
case "$mode" in --record|--extra|--basic|--roster|--order) ;; *) echo "Use --basic, --extra, --roster, --order or --record"; exit 2;; esac
order=smart
extra=()
if [[ "$mode" == --order && "${2:-}" == --recent ]]; then
    order=recent
    extra+=(--recent)
fi
if pgrep -x zOrbit >/dev/null; then
    echo "Close other copies of zOrbit before using the integration harness." >&2
    exit 1
fi
echo "Testing on this desktop. Leave the keyboard and pointer idle until the test finishes."
mkdir -p Local
Tests/Integration/fixtures.sh "$mode"
swiftc -parse-as-library Tests/Integration/Run.swift -o Local/Smoke
if [[ "$mode" == "--record" ]]; then
    swiftc -parse-as-library Tests/Integration/Record.swift -o Local/Record
fi
build=1
if [[ "$mode" == "--roster" || "$mode" == "--order" ]]; then build=roster; fi
TEST_BUNDLE="$build" Scripts/build-app.sh
# Allow the Return that started the test to age out of its idle-input guard.
if (( SECONDS < 13 )); then sleep "$((13 - SECONDS))"; fi
if pgrep -x zOrbit >/dev/null; then
    echo "Close other copies of zOrbit before using the integration harness." >&2
    exit 1
fi
app="$PWD/.build/Integration/zOrbit.app"
"$app/Contents/MacOS/zOrbit" -welcomed YES -shortcut optionTab -switchOrder "$order" -centerArt ink >Local/integration.log 2>&1 &
pid=$!
trap 'kill -TERM "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
sleep 0.9
Local/Smoke "$pid" "$mode" ${extra[@]+"${extra[@]}"}
