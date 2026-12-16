#!/bin/sh
# Builds Mterm and installs it as ~/Applications/Mterm.app
set -e
cd "$(dirname "$0")"
swift build -c release
BIN=$(swift build -c release --show-bin-path)
APP="$HOME/Applications/Mterm.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Mterm" "$APP/Contents/MacOS/Mterm"
# App icon, drawn by a small script.
mkdir -p build
if [ ! -s build/AppIcon.icns ] || [ tools/icon.swift -nt build/AppIcon.icns ]; then
    swiftc -O tools/icon.swift -o build/icon-gen && build/icon-gen build/AppIcon.iconset \
        && iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns || echo "warning: icon not built"
fi
[ -s build/AppIcon.icns ] && cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# SwiftPM resource bundles of dependencies, if any
for bundle in "$BIN"/*.bundle; do
    [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Mterm</string>
    <key>CFBundleDisplayName</key><string>Mterm</string>
    <key>CFBundleIdentifier</key><string>com.marcel.marcelterm</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleExecutable</key><string>Mterm</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>NSHumanReadableCopyright</key><string>Developed by Marcel and his friend Claudiu</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF
codesign --force --sign - "$APP"
echo "Installed $APP"
