#!/bin/bash
# Builds build/WidgetDock.app. Signs with your free Apple Development identity if you have one,
# so macOS keeps permissions between builds; falls back to ad-hoc signing.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/WidgetDock.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/WidgetDock" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
ID=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP" 2>&1 | grep -v "replacing existing signature" || true
echo "Built $APP ($([ -n "$ID" ] && echo "signed with your Apple Development identity" || echo "ad-hoc signed"))"
