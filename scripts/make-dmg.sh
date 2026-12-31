#!/bin/zsh
# Packs build/Pier.app into build/Pier.dmg (drag-to-Applications layout).
set -e
cd "$(dirname "$0")/.."
STAGE=build/dmg
rm -rf "$STAGE" build/Pier.dmg
mkdir -p "$STAGE"
cp -R build/Pier.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Pier" -srcfolder "$STAGE" -ov -format UDZO build/Pier.dmg >/dev/null
rm -rf "$STAGE"
echo "Fertig: $PWD/build/Pier.dmg"
