#!/bin/zsh
# Builds Pier and installs it to /Applications, then restarts it from there.
set -e
cd "$(dirname "$0")/.."
./scripts/build-app.sh
pkill -x Pier || true
sleep 1
rm -rf /Applications/Pier.app
cp -R build/Pier.app /Applications/Pier.app
open /Applications/Pier.app
echo "Installiert: /Applications/Pier.app"
