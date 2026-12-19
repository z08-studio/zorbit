#!/bin/bash
# Explicit distribution build. Development builds never contact the notary service.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${CODE_SIGN_IDENTITY:?Set your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set your notarytool keychain profile name}"
if [[ "$CODE_SIGN_IDENTITY" == "-" || "${TEST_BUNDLE:-0}" != 0 ]]; then
    echo "A distribution build requires Developer ID signing and the production bundle." >&2
    exit 2
fi
if [[ ! -x .build/dmg-tools/bin/dmgbuild ]]; then
    echo "Run make dmg-tools before a distribution build." >&2
    exit 2
fi
version="$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)"
file="zOrbit-$version.dmg"
mkdir -p dist
stage="$(mktemp -d "$PWD/dist/.release.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

notarize() {
    local archive="$1" report="$stage/$2.json"
    echo "Submitting $2 for notarization"
    xcrun notarytool submit "$archive" --keychain-profile "$NOTARY_PROFILE" \
        --wait --output-format json > "$report" || { cat "$report" >&2; return 1; }
    plutil -extract id raw -o - "$report"
    if [[ "$(plutil -extract status raw -o - "$report")" != "Accepted" ]]; then
        cat "$report" >&2
        return 1
    fi
    echo "Apple accepted $2"
}

export ZORBIT_DISTRIBUTION=1
UNIVERSAL=1 Scripts/build-app.sh
codesign --verify --strict --deep --all-architectures \
    -R '=anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' zOrbit.app
ditto -c -k --keepParent zOrbit.app "$stage/zOrbit.zip"
notarize "$stage/zOrbit.zip" app
xcrun stapler staple zOrbit.app
xcrun stapler validate zOrbit.app
spctl --assess --type execute --verbose=2 zOrbit.app

# Keep the app ticket when the user copies zOrbit out of the disk image.
ZORBIT_OUTPUT="$stage" Scripts/disk-image.sh
notarize "$stage/$file" installer
xcrun stapler staple "$stage/$file"
(cd "$stage" && shasum -a 256 "$file" > "$file.sha256")
REQUIRE_NOTARIZATION=1 ZORBIT_COMPARE_APP=1 Scripts/verify.sh "$stage/$file"
mv -f "$stage/$file" "$stage/$file.sha256" dist/
echo "Notarized installer in dist/$file"
