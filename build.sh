#!/bin/bash
# Baut Textli.app, installiert sie in den Programme-Ordner und legt sie ins Dock.
set -euo pipefail

APP="Textli"
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null 2>&1; then
    echo "Swift fehlt. Bitte zuerst die Entwicklerwerkzeuge installieren:"
    echo "    xcode-select --install"
    echo "Danach dieses Skript erneut starten."
    exit 1
fi

echo "→ Baue $APP …"
rm -rf build
BUNDLE="build/$APP.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

swiftc -O main.swift Editor.swift Prefs.swift Theme.swift Settings.swift \
    -o "$BUNDLE/Contents/MacOS/$APP" -framework Cocoa -framework Carbon
cp Info.plist "$BUNDLE/Contents/Info.plist"

# Git-Stand und Quellordner einbauen (für „Nach Updates suchen“)
PLIST="$BUNDLE/Contents/Info.plist"
if git rev-parse HEAD >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Add :TextliCommit string $(git rev-parse HEAD)" "$PLIST"
fi
/usr/libexec/PlistBuddy -c "Add :TextliSourceDir string $(pwd)" "$PLIST"

echo "→ Erstelle Icon …"
if [ -f icon.png ]; then
    echo "   (verwende eigenes Bild icon.png)"
    sips -s format png -z 1024 1024 icon.png --out build/icon_1024.png >/dev/null
else
    swiftc make_icon.swift -o build/make_icon -framework Cocoa
    build/make_icon build/icon_1024.png
fi
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s           build/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png"    >/dev/null
    sips -z $((s*2)) $((s*2)) build/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$BUNDLE" >/dev/null 2>&1

# Installieren
if [ -w /Applications ]; then DEST="/Applications"; else DEST="$HOME/Applications"; mkdir -p "$DEST"; fi
if pgrep -x "$APP" >/dev/null; then
    osascript -e "tell application \"$APP\" to quit" || true
    sleep 1
fi
rm -rf "$DEST/$APP.app"
cp -R "$BUNDLE" "$DEST/"
echo "→ Installiert in $DEST/$APP.app"

# Ins Dock legen (nur falls noch nicht drin)
if ! defaults read com.apple.dock persistent-apps 2>/dev/null | grep -q "$APP.app"; then
    defaults write com.apple.dock persistent-apps -array-add \
      "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>$DEST/$APP.app</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>"
    echo "→ Zum Dock hinzugefügt"
fi

# Icon-Zwischenspeicher auffrischen, damit Finder und Dock das neue Icon zeigen
touch "$DEST/$APP.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/$APP.app" >/dev/null 2>&1 || true
killall Dock || true

open "$DEST/$APP.app"
echo "Fertig!"
