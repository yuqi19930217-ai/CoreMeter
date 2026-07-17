#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
APP="$ROOT/dist/CoreMeter.app"
ICONSET="$ROOT/.build/AppIcon.iconset"
MASTER_ICON="$ROOT/.build/AppIcon-1024.png"
ARCHS_STRING="${COREMETER_ARCHS:-arm64 x86_64}"
SIGN_IDENTITY="${CODE_SIGN_IDENTITY:--}"

cd "$ROOT"

BINARIES=()
for ARCH in ${(z)ARCHS_STRING}; do
    SCRATCH="$ROOT/.build/${ARCH}-release"
    TRIPLE="${ARCH}-apple-macosx14.0"
    swift build \
        --scratch-path "$SCRATCH" \
        --triple "$TRIPLE" \
        -c release \
        --product CoreMeter
    BIN_DIR="$(swift build \
        --scratch-path "$SCRATCH" \
        --triple "$TRIPLE" \
        -c release \
        --show-bin-path)"
    BINARIES+=("$BIN_DIR/CoreMeter")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/CoreMeter"
cp "$ROOT/AppResources/Info.plist" "$APP/Contents/Info.plist"
chmod 755 "$APP/Contents/MacOS/CoreMeter"

swift "$ROOT/scripts/generate-icon.swift" "$MASTER_ICON"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for spec in "16:16" "16:32" "32:32" "32:64" "128:128" "128:256" "256:256" "256:512" "512:512" "512:1024"; do
    name="${spec%%:*}"
    pixels="${spec##*:}"
    if [[ "$pixels" -eq "$name" ]]; then
        output="$ICONSET/icon_${name}x${name}.png"
    else
        output="$ICONSET/icon_${name}x${name}@2x.png"
    fi
    sips -z "$pixels" "$pixels" "$MASTER_ICON" --out "$output" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --deep --sign - "$APP"
else
    codesign \
        --force \
        --deep \
        --options runtime \
        --timestamp \
        --sign "$SIGN_IDENTITY" \
        "$APP"
fi

plutil -lint "$APP/Contents/Info.plist"
codesign --verify --deep --strict "$APP"
lipo -archs "$APP/Contents/MacOS/CoreMeter"

echo "$APP"
