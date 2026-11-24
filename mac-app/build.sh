#!/bin/bash
# Builds "Classroom Panel.app" in /Applications (or ~/Applications if not writable).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
DEST="/Applications"
[ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
APP="$DEST/Classroom Panel.app"
TMP="$(mktemp -d)"

sed "s|__ROOT__|$ROOT|" "$HERE/PanelKlasu.applescript" >"$TMP/app.applescript"
rm -rf "$APP"
osacompile -s -o "$APP" "$TMP/app.applescript"

mkdir -p "$TMP/icon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$HERE/icon-1024.png" --out "$TMP/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$HERE/icon-1024.png" --out "$TMP/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/icon.iconset" -o "$APP/Contents/Resources/applet.icns"
rm -f "$APP/Contents/Resources/Assets.car"
/usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$APP/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.school-lab.panel" "$APP/Contents/Info.plist" 2>/dev/null ||
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string local.school-lab.panel" "$APP/Contents/Info.plist"
codesign --force --deep -s - "$APP"
touch "$APP"
rm -rf "$TMP"
echo "$APP"
