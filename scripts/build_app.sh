#!/usr/bin/env bash
# Build Studio Monitor (app + widget) bằng Xcode, đóng gói .zip (tự cập nhật) và .dmg (cài tay).
# Phiên bản đọc từ file VERSION (một nguồn duy nhất); số build lấy từ BUILD_NUMBER.
# Cần: Xcode, xcodegen; tuỳ chọn create-dmg (để có nền DMG đẹp).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="${BUILD_NUMBER:-1}"
APP_NAME="StudioMonitor"

xcodegen generate --spec project.yml --quiet
xcodebuild -project "${APP_NAME}.xcodeproj" -scheme "${APP_NAME}" -configuration Release \
  -derivedDataPath build -destination "generic/platform=macOS" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
  -quiet build

rm -rf dist
mkdir -p dist
ditto "build/Build/Products/Release/${APP_NAME}.app" "dist/${APP_NAME}.app"
APP="dist/${APP_NAME}.app"
plutil -lint "$APP/Contents/Info.plist"
test -d "$APP/Contents/PlugIns/${APP_NAME}Widget.appex" || { echo "Thiếu widget trong app"; exit 1; }
codesign --verify --deep --strict --verbose=1 "$APP"
echo "Phiên bản: $(defaults read "$PWD/$APP/Contents/Info" CFBundleShortVersionString) ($(defaults read "$PWD/$APP/Contents/Info" CFBundleVersion))"

ZIP="dist/${APP_NAME}-${VERSION}-b${BUILD}.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Đã tạo: $ZIP"

# DMG: nền có mũi tên kéo thả; không có create-dmg hoặc lỗi Finder thì làm DMG đơn giản.
DMG="dist/${APP_NAME}-${VERSION}-b${BUILD}.dmg"
STAGE="build/dmg-stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"
ditto "$APP" "$STAGE/${APP_NAME}.app"
tiffutil -cathidpicheck packaging/dmg-background.png packaging/dmg-background@2x.png -out build/dmg-background.tiff
made=0
if command -v create-dmg >/dev/null; then
  for attempt in 1 2 3; do
    rm -f "$DMG"
    if create-dmg --volname "Studio Monitor" --background build/dmg-background.tiff \
         --window-pos 200 120 --window-size 660 420 --icon-size 128 \
         --icon "${APP_NAME}.app" 165 215 --hide-extension "${APP_NAME}.app" \
         --app-drop-link 495 215 "$DMG" "$STAGE"; then made=1; break; fi
    sleep 5
  done
fi
if [ "$made" = 0 ]; then
  echo "create-dmg không dùng được, tạo DMG đơn giản."
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Studio Monitor" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
fi
hdiutil verify "$DMG"
echo "Đã tạo: $DMG"
