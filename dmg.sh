#!/bin/zsh
# Збирає build/Rozvorot-mac-x64.dmg і build/Rozvorot-mac-arm64.dmg
set -e
cd "${0:h}"
for arch name in x86_64 x64 arm64 arm64; do
  ./build.sh $arch
  image=$(mktemp -d)
  ditto build/Rozvorot.app $image/Rozvorot.app
  ln -s /Applications $image/Applications
  hdiutil create -quiet -ov -volname Rozvorot -srcfolder $image -format UDZO build/Rozvorot-mac-$name.dmg
  rm -r $image
done
