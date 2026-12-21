#!/bin/bash
# Builds the app, then packs dist/WidgetDock.dmg (drag the app onto the Applications shortcut).
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
STAGE=$(mktemp -d)
cp -R build/WidgetDock.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p dist; rm -f dist/WidgetDock.dmg
hdiutil create -volname WidgetDock -srcfolder "$STAGE" -ov -format UDZO dist/WidgetDock.dmg >/dev/null
rm -rf "$STAGE"
echo "Made dist/WidgetDock.dmg"
