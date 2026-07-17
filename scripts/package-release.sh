#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
APP="$ROOT/dist/CoreMeter.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/AppResources/Info.plist")"
DMG="$ROOT/dist/CoreMeter-$VERSION.dmg"
STAGING="$(mktemp -d /tmp/coremeter-release.XXXXXX)"

if [[ -n "${NOTARYTOOL_PROFILE:-}" && "${CODE_SIGN_IDENTITY:--}" == "-" ]]; then
    echo "公证需要 CODE_SIGN_IDENTITY 指向 Developer ID Application 证书。" >&2
    exit 2
fi

cleanup() {
    rm -rf "$STAGING"
}
trap cleanup EXIT

"$ROOT/scripts/build-app.sh"

ditto "$APP" "$STAGING/CoreMeter.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
    -quiet \
    -volname "CoreMeter" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG"

if [[ -n "${NOTARYTOOL_PROFILE:-}" ]]; then
    xcrun notarytool submit \
        "$DMG" \
        --keychain-profile "$NOTARYTOOL_PROFILE" \
        --wait
    xcrun stapler staple "$DMG"
fi

echo "$DMG"
