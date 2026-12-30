#!/bin/sh
# Build Boards.app into ~/Applications. Usage: ./build.sh
set -e
cd "$(dirname "$0")"
APP=~/Applications/Boards.app
[ -f Boards.icns ] || python3 icon.py
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library Boards.swift -o "$APP/Contents/MacOS/Boards"
cp Boards.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Boards</string>
<key>CFBundleIdentifier</key><string>com.zacfinkelstein.boards</string>
<key>CFBundleExecutable</key><string>Boards</string>
<key>CFBundleIconFile</key><string>Boards</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
~/Projects/letter-icons/glass/apply.sh Boards "$APP" || codesign -s - --force "$APP" >/dev/null 2>&1 || true  # layered icon, then signs
touch "$APP"
echo "built $APP"
