# WidgetDock

A small floating widget bar for macOS 14+ (clock, weather, pinned apps, CPU/memory/battery rings, Now Playing, progress tiles), with profiles, a widget browser and a Settings window. Built in Swift/SwiftUI, no dependencies, no accounts. Weather comes from [Open-Meteo](https://open-meteo.com/) (free, non-commercial use, CC BY 4.0).

## Build and run

```bash
cd WidgetDock
./build.sh                 # builds build/WidgetDock.app
open build/WidgetDock.app
./make-dmg.sh              # builds dist/WidgetDock.dmg
build/WidgetDock.app/Contents/MacOS/WidgetDock --selftest   # logic checks
```

Needs Xcode (free). `build.sh` signs with your free Apple Development identity if you have one, otherwise ad-hoc.

## Installing the DMG on another Mac

The app is not notarized (that needs the paid Apple Developer Program), so macOS blocks it the first time. Right-click the app, choose Open, then confirm. Or run `xattr -dr com.apple.quarantine /Applications/WidgetDock.app`.

## Use

- Menu bar icon: Widgets & Profiles, Settings, Reset Position, Launch at Login, Quit.
- Drag the bar anywhere; it snaps to the middle and the bottom when close (Settings > General).
- Shortcuts: ⌃⌥⌘D hide/show, ⌃⌥⌘1 to ⌃⌥⌘8 switch profile.

## Notes

- Now Playing reads Music and Spotify through AppleScript (macOS asks for Automation permission).
- `recon.md` and `features.csv` in `replica/` hold the feature research this was built from; `JOURNAL.md` is the project log.

## License

MIT, see [LICENSE](LICENSE). Weather data from Open-Meteo has its own terms (see above).
