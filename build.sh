#!/bin/zsh
# ./build.sh [arm64|x86_64]: збирає build/Rozvorot.app, типово для цього Mac
set -e
cd "${0:h}"
contents="build/Rozvorot.app/Contents"
version=$(awk '/^## /{print $2; exit}' CHANGELOG.md)
mkdir -p $contents/{MacOS,Resources/Web}
cp Web/* $contents/Resources/Web/
cp Icon/AppIcon.icns $contents/Resources/
cat > $contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Rozvorot</string>
<key>CFBundleIdentifier</key><string>io.github.byhaskell.rozvorot</string>
<key>CFBundleExecutable</key><string>Rozvorot</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleDevelopmentRegion</key><string>uk</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -swift-version 5 -O -parse-as-library -target ${1:-$(uname -m)}-apple-macos15.0 Sources/*.swift -o $contents/MacOS/Rozvorot
codesign --force --sign - "build/Rozvorot.app"
echo "Готово: ${PWD}/build/Rozvorot.app"
