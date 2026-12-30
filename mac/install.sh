#!/bin/bash
# Builds Cat Cursor.app from the code in this folder, puts it in my own Applications folder and starts it.
set -e
cd "$(dirname "$0")"

if ! xcode-select -p >/dev/null 2>&1; then
    echo "This needs Apple's free command line tools. Run this first, then try again:  xcode-select --install"
    exit 1
fi

work="$(mktemp -d)"
app="$work/Cat Cursor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
echo "Building..."
swiftc -O *.swift -o "$app/Contents/MacOS/CatCursor"

# The icon, in every size the Mac wants
icons="$work/cat.iconset"
mkdir "$icons"
"$app/Contents/MacOS/CatCursor" --icon "$work/face.png"
for size in 16 32 128 256 512; do
    sips -z $size $size "$work/face.png" --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$work/face.png" --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/cat.icns"
codesign --force --sign - "$app"

pkill -x CatCursor && sleep 1 || true        # stop an older cat first
mkdir -p ~/Applications
ditto "$app" ~/Applications/"Cat Cursor.app"
open ~/Applications/"Cat Cursor.app"
echo "Done. The cat's face is in the menu bar, and the app is in the Applications folder in your home folder."
