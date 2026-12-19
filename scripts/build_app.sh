#!/usr/bin/env bash
# Build StudioMonitor.app (arm64) và nén thành zip trong dist/.
# Phiên bản đọc từ file VERSION (một nguồn duy nhất); số build lấy từ BUILD_NUMBER.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="${BUILD_NUMBER:-1}"
APP_NAME="StudioMonitor"
APP="dist/${APP_NAME}.app"

swift build -c release --arch arm64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
sed -e "s/__VERSION__/${VERSION}/" -e "s/__BUILD__/${BUILD}/" packaging/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

# Ký ad-hoc (không cần tài khoản Apple Developer).
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"

ZIP="dist/${APP_NAME}-${VERSION}-b${BUILD}.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Đã tạo: $ZIP"

# DMG: app + lối tắt Applications để kéo thả cài đặt.
DMG="dist/${APP_NAME}-${VERSION}-b${BUILD}.dmg"
STAGE="dist/dmg-stage"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/${APP_NAME}.app"
ln -s /Applications "$STAGE/Applications"
# hdiutil trên máy CI đôi khi báo "Resource busy" → thử lại vài lần.
for attempt in 1 2 3 4 5; do
  if hdiutil create -volname "Studio Monitor" -srcfolder "$STAGE" -ov -format UDZO "$DMG"; then break; fi
  [ "$attempt" = 5 ] && exit 1
  sleep 5
done
rm -rf "$STAGE"
hdiutil verify "$DMG"
echo "Đã tạo: $DMG"
