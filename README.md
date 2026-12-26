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

- Menu bar icon: Widgets, Settings, Reset Position, Launch at Login, Quit.
- Drag the bar anywhere; it snaps to the middle and the bottom when close (Settings > General).
- Shortcuts: ⌃⌥⌘D hide/show, ⌃⌥⌘1 to ⌃⌥⌘8 switch profile.

If you keep WidgetDock in the macOS Dock, clicking its icon opens the Widgets window.

## Notch

On a MacBook with a notch, move the pointer to the notch and it opens; move away and it closes. Tabs along the top:

- **Home:** Now Playing with its controls, and your next events (press Show events once to allow Calendar).
- **File shelf:** drag files onto the notch to park them, drag them out later. The files stay where they are.
- **Clipboard:** your last 20 copies; click one to copy it again. Kept in memory only, gone when the app quits, and copies that password managers mark private are skipped. Settings > General turns it off.
- **Timer:** 1 to 45 minutes, with pause, add a minute and cancel.
- **Widgets:** the notch's own widgets, separate from the bar's. Press + there, or pick Notch in the Widgets window, to add any widget. Right-click one to change its size or settings, or remove it.

While closed, the notch widens to show music that is playing, a running timer, volume and brightness changes, and plugging in, unplugging or low battery. Settings > General turns the whole notch off. Quit other notch apps or the two will draw over each other.

## Editing widgets

Right-click (or control-click) any widget on the bar to edit it.

- **Size:** every widget has sizes, like Apple's: **S** is a square block, **M**, **L** and **XL** are wider and show more. Apps: S is a square (one big app, two side by side, or a 2 x 2 grid), M puts them all side by side, L adds names. Stats: S is a square of small rings, M a row of rings, L adds labels. Claude Usage: S is just the ring, L shows the 5-hour and weekly numbers. Now Playing: S is the artwork (tap to play/pause), M adds play/pause and next, L adds the title, progress and previous, XL has all five controls. Widgets that only make sense wide (Volume, Brightness) offer M and L.
- **Apps:** pick 1 to 4 apps.
- **Stats:** one widget with rings you choose: CPU, RAM, memory used (GB), disk, battery, Wi-Fi signal.
- **Weather:** its own city, and the source: Open-Meteo or wttr.in.
- **Habit tracker:** tap a dot or the big circle to mark a day. Optionally give it a URL on your website that returns the days you did it, as JSON: `["2026-12-20", "2026-12-21"]` or `{"done": [...]}` (day-of-month numbers also work). It is read-only.
- **Claude Usage:** the current 5-hour session (thick ring) and the week (thin ring). It first tries the real numbers: it reads the login Claude Code keeps in your Keychain (read-only, never refreshed or changed) and asks Anthropic's usage service, an undocumented endpoint that could change. That login only stays valid while the `claude` command in a terminal has used it recently (about every 8 hours); if it has expired, or you decline the Keychain prompt, the widget falls back to counting Claude Code tokens from `~/.claude/projects` on this Mac against limits you set (nothing leaves your Mac). Tap "Use now" when Claude says you hit a limit to calibrate the fallback. Claude.ai chats and other devices are not counted in the fallback.

## Notes

- **Now Playing** shows whatever macOS says is playing: browser tabs, Music, Spotify, video apps. It has previous/next track, back and forward 10 seconds, and play/pause. It uses the private MediaRemote framework through a small helper (`WidgetDock/Helper/wdnp.m`) that runs inside Apple's `/usr/bin/perl`, because macOS 15.4 and later only let Apple-signed programs read that info. A future macOS update could block this; the widget then says it isn't available. Seeking and skipping only work in apps that support them.
- **Volume** and **Brightness** widgets: drag the slider (click the speaker to mute). Brightness covers the built-in display only and uses the private DisplayServices framework; Macs without a built-in display don't get it.
- **Habit Tracker** syncs with the [Habit Journal site](https://habit-journal-kappa.vercel.app): everyone has their own account there. On the site open Account > API keys, make a **Read only** key, then right-click the widget and paste it. The key goes in your Mac's Keychain, and days where you met your daily goal light up. It is read-only: ticks you make on the bar aren't sent back. Without a key the widget works offline as a plain tracker (or reads a JSON URL you type in).
- **Swap with the Dock**: if your macOS Dock is set to hide, the bar slides down off the screen while the Dock is showing and comes back when it hides, so they never overlap. It only matters when the bar sits at the bottom edge, and it needs the same Accessibility permission. Settings > General turns it off.
- **Fade over text fields**: the bar turns almost transparent (and clicks pass through) while it covers an address bar, a search box or the text you're typing. It needs Accessibility permission (System Settings > Privacy & Security > Accessibility); without it the bar just never fades. Settings > General turns it off. Big text areas only fade when the caret is near the bar; some web apps don't expose their fields, so they may not trigger it.
- `recon.md` and `features.csv` in `replica/` hold the feature research this was built from; `JOURNAL.md` is the project log.

## License

MIT, see [LICENSE](LICENSE). Weather data from Open-Meteo has its own terms (see above).
