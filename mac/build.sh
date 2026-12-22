#!/bin/sh
# Builds "Personal Finance.app". Add --install to copy it to your Applications folder.
set -eu
cd "$(dirname "$0")"

swift build -c release
app="build/Personal Finance.app"
rm -rf "$app" build/icon.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/PersonalFinance" "$app/Contents/MacOS/"
swift make-icon.swift build/icon.iconset
iconutil -c icns build/icon.iconset -o "$app/Contents/Resources/AppIcon.icns"
rm -rf build/icon.iconset
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Personal Finance</string>
    <key>CFBundleIdentifier</key><string>io.github.pavithran-francis.personal-finance</string>
    <key>CFBundleExecutable</key><string>PersonalFinance</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.finance</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built mac/$app"

if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/Personal Finance.app"
    cp -R "$app" "$HOME/Applications/"
    echo "Installed in $HOME/Applications"
fi
