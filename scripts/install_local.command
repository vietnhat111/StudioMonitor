#!/bin/bash
# Cài Studio Monitor từ file .dmg mới nhất trong thư mục Tải về:
# thoát bản đang chạy → gỡ bản cũ → cài bản mới vào Applications → mở app.
# Bấm đúp file này trong Finder là chạy.
set -u
APP_NAME="StudioMonitor"
DEST="/Applications/${APP_NAME}.app"
DMG="$(ls -t "$HOME"/Downloads/${APP_NAME}-*.dmg 2>/dev/null | head -1)"

if [ -z "$DMG" ]; then
  echo "❌ Không thấy file ${APP_NAME}-*.dmg trong thư mục Tải về."
  read -n 1 -s -r -p "Nhấn phím bất kỳ để đóng…"; exit 1
fi
echo "📦 Dùng file: $(basename "$DMG")"

echo "⏹  Thoát bản đang chạy…"
osascript -e "quit app \"${APP_NAME}\"" >/dev/null 2>&1
for _ in $(seq 1 20); do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.25; done
pkill -x "$APP_NAME" >/dev/null 2>&1

echo "💿 Mở file cài…"
MNT="$(hdiutil attach -nobrowse -readonly "$DMG" | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)"
if [ -z "$MNT" ] || [ ! -d "$MNT/${APP_NAME}.app" ]; then
  echo "❌ Không mở được file .dmg."
  read -n 1 -s -r -p "Nhấn phím bất kỳ để đóng…"; exit 1
fi

echo "🗑  Gỡ bản cũ và cài bản mới…"
BACKUP="${DEST}.old-$$"
[ -e "$DEST" ] && mv "$DEST" "$BACKUP"
if ditto "$MNT/${APP_NAME}.app" "$DEST"; then
  rm -rf "$BACKUP"
else
  echo "❌ Cài thất bại, khôi phục bản cũ."
  rm -rf "$DEST"; [ -e "$BACKUP" ] && mv "$BACKUP" "$DEST"
fi
hdiutil detach "$MNT" -quiet >/dev/null 2>&1
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null

VERSION="$(defaults read "$DEST/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
echo "✅ Đã cài Studio Monitor ${VERSION}. Đang mở…"
open "$DEST"
sleep 1
osascript -e 'tell application "Terminal" to close front window' >/dev/null 2>&1 &
exit 0
