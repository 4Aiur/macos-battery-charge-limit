#!/bin/bash
# Copyright 2026 Battery Limiter contributors
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."

BCLM_REPO="${BCLM_REPO:-$PWD/vendor/bclm_loop}"
if [ -z "${BCLM_LOOP_BINARY:-}" ]; then
    if [ ! -d "$BCLM_REPO" ]; then
        echo "error: vendored bclm_loop source not found at $BCLM_REPO" >&2
        echo "       set BCLM_REPO or BCLM_LOOP_BINARY" >&2
        exit 1
    fi
    swift build --package-path "$BCLM_REPO" --scratch-path "$PWD/.build/vendor-bclm" \
        -c release --disable-sandbox --arch arm64
fi
BCLM_BINARY="${BCLM_LOOP_BINARY:-$PWD/.build/vendor-bclm/release/bclm_loop}"
if [ ! -x "$BCLM_BINARY" ]; then
    echo "error: bclm_loop binary not found at $BCLM_BINARY" >&2
    exit 1
fi

swift build -c release --disable-sandbox --arch arm64

APP="dist/Battery Limiter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp .build/release/battery-limiter "$APP/Contents/MacOS/BatteryLimiter"
cp "$BCLM_BINARY" "$APP/Contents/Resources/bclm_loop"
chmod +x "$APP/Contents/Resources/bclm_loop"

# App icon: render 1024px master, then build a standard .icns.
ICON_TMP="$PWD/.build/icon-tmp"
rm -rf "$ICON_TMP"
mkdir -p "$ICON_TMP/AppIcon.iconset"
.build/release/battery-limiter-icon "$ICON_TMP/AppIcon-1024.png"
for spec in "16:icon_16x16.png" "32:icon_16x16@2x.png" "32:icon_32x32.png" "64:icon_32x32@2x.png" "128:icon_128x128.png" "256:icon_128x128@2x.png" "256:icon_256x256.png" "512:icon_256x256@2x.png" "512:icon_512x512.png" "1024:icon_512x512@2x.png"; do
    size="${spec%%:*}"
    name="${spec#*:}"
    cp "$ICON_TMP/AppIcon-1024.png" "$ICON_TMP/AppIcon.iconset/$name"
    sips -z "$size" "$size" "$ICON_TMP/AppIcon.iconset/$name" >/dev/null
done
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$ICON_TMP/AppIcon.iconset"
rm -rf "$ICON_TMP"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BatteryLimiter</string>
<key>CFBundleIdentifier</key><string>app.macos.batterylimiter</string>
<key>CFBundleName</key><string>Battery Limiter</string>
<key>CFBundleDisplayName</key><string>Battery Limiter</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>Copyright 2026 Battery Limiter contributors. GPL-3.0</string>
</dict></plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "built: $APP"
echo "embedded: $BCLM_BINARY"
