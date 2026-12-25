#!/bin/zsh
# Збирає build/Rozvorot.app
set -e
cd "${0:h}"
contents="build/Rozvorot.app/Contents"
mkdir -p $contents/{MacOS,Resources/Web}
cp Web/* $contents/Resources/Web/
cat > $contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Rozvorot</string>
<key>CFBundleIdentifier</key><string>io.github.byhaskell.rozvorot</string>
<key>CFBundleExecutable</key><string>Rozvorot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleDevelopmentRegion</key><string>uk</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -swift-version 5 -O -parse-as-library -target $(uname -m)-apple-macos15.0 Sources/*.swift -o $contents/MacOS/Rozvorot
codesign --force --sign - "build/Rozvorot.app"
echo "Готово: ${PWD}/build/Rozvorot.app"
