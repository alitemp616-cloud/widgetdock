# CoolDock recon map

Date: 2026-12-20 · Method: public pages only, read one page at a time (marketing site, docs, changelog, roadmap, FAQ). No app binary, no bundles, no network inspection, no account.
Original: CoolDock by Appit Studio (acquired from Solt Wagner 2026-09-02), macOS 14+, native app. Current version at time of reading: v2.2.7 (2026-12-13).

## 1. Scope

- App / platform: CoolDock, macOS desktop.
- Slice: everything (user asked for all features), but phased. The core loop is a second dock bar with pinned apps plus live widgets.
- For whom: the user's own Mac, built for free. Not for sale. (If you ever sell it, drop the "free" assumptions below: Open-Meteo is non-commercial only, and you would need the $99 Apple program.)

## 2. Sources

| source | URL | what it gave |
| --- | --- | --- |
| marketing site | https://cooldock.app/ | positioning, 6 widget groups, pricing |
| docs (21 pages) | https://cooldock.app/docs | the complete feature list and every setting |
| changelog | https://cooldock.app/updates | 2.2.7 back to 1.0, shows what users demanded |
| roadmap | https://cooldock.app/roadmap | 58 new + 102 completed requests = real user priorities |
| FAQ | https://cooldock.app/#faq | permissions, privacy, licensing |
| widgets index | https://cooldock.app/widgets | SEO pages only; says 160+ widgets |
| reference OSS | DockDoor, Docky, Stats, mediaremote-adapter, SwiftTempBar | see section 10 |

## 3. Screen inventory

| ID | screen | how you get there | purpose | key components | states seen |
| --- | --- | --- | --- | --- | --- |
| S01 | Dock bar | always on screen (or edge reveal) | main surface | app tiles, widget tiles, dividers, spaces, profile tab strip, drag handle (floating) | hidden, revealed, floating, fullscreen-hidden, scrolling overflow, empty (shows Open Widgets) |
| S02 | Widget browser | right-click > Widgets, menu bar > Widgets, ⌘F search | add/reorder widgets | category list, search, cards | search results, setup-needed card, conditional cards (battery, AirPods, App Volume, On a Call) |
| S03 | Widget setup panel | add a connected/configurable widget | account, location, symbol, folder | form, token fields, Load Entities | needs auth, connected, error, Review (custom data not approved) |
| S04 | Custom Data wizard | System > Custom Data | build own value tile | 4 steps: Method, Setup, Value, Style | each step, preview |
| S05 | Folder gallery / Stack | click folder | browse files | search, sort, breadcrumbs, icon size | gallery, stack, network error + Reconnect |
| S06 | Applications gallery | Applications tile | all apps | favorites star, category tabs, icon size, groups | |
| S07 | Trash gallery | Trash tile | restore/delete | search, multi-select, Put Back | empty, selected |
| S08 | Window previews popover | hover running app | window thumbnails | thumbnails, close button, layout controls, Minimized badge | no Screen Recording (icon only) |
| S09 | App right-click menu | right-click app | app actions | windows list, New Window, Open Recent, Options, Quit | pinned vs running |
| S10 | Widget right-click menu | right-click widget | customize/refresh/size/visibility | | varies per widget |
| S11 | Hover cards | hover widget | details | | |
| S12 | Widget expanded panels | click widget | mini window (music, calendar, clipboard, File Shelf...) | | |
| S13 | Settings | menu bar > Settings, ⌘, | all config | sidebar with search, panes: General, Dock (Apps/Folders/Dragging/Widgets/Window Effects), Layout, Screens, Profiles, Appearance, Shortcuts, Privacy, AI Assistant, About, License | |
| S14 | Layout scenario cards | Settings > Layout | pick placement | 9 cards + placement controls | custom layout state |
| S15 | Menu bar menu | menu bar icon | widgets, settings, layout, help | | |
| S16 | Onboarding | first run / Show Onboarding | permissions + live apps | | |
| S17 | License activation | first run | key entry | | blocked version, recovery (skip in clone) |
| S18 | AI request approval window | assistant action | allow once / session / deny | | |
| S19 | Describe a Change sheet | Settings search 3+ words | NL settings diff | list of changes, Apply, Undo | Apple Intelligence off |

## 4. User flows

- F01 Add a widget: S01 right-click > Widgets -> S02 click card -> (S03 if needed) -> tile appears. Happy path 2 to 3 clicks.
- F02 Add app: S02 Apps > More Apps -> tick -> Add; or drag from Finder (1 gesture).
- F03 Switch profile: hover bar -> tab (1 click), or drag across bar, or ⌃⌥⌘+number, or URL / Shortcut / Focus.
- F04 Choose layout: S13 Layout -> click card. Edge: macOS Dock must be auto-hidden / hidden / moved; restore on quit.
- F05 Window preview and place: hover app -> S08 -> click layout control.
- F06 Build Custom Data tile: S04 four steps -> Add to Dock. Edge: review/approval before it runs.
- F07 Ask AI to configure: install MCP in client -> read-only -> user turns on Allow changes -> approval sheets -> Undo.
- F08 Move to new Mac: Export Profiles -> Import (preview first).
- F09 Recover lost dock: menu bar > Layout > Reset Layout.

## 5. Components

App tile (running dot, badge, hover effect, drag), widget tile (frosted, sizes 1-3 slots, compact), divider/space, folder tile (icon or stack preview, color), gallery panel, popover/hover card, profile tab strip, drag handle, settings sidebar with search, scenario card, toggle row, segmented picker, color picker, shortcut recorder, approval sheet, toast/alert, quick-look preview. Style: Liquid Glass plate, frosted tiles, SF Symbols.

## 6. Inferred data model (guesses marked)

- Profile: id, name (24 chars), order, widgets[], ownLayout?, ownScreens? (up to 8). evidence docs/profiles. high
- DockItem: id, kind (app | folder | appFolder | widget | divider | space | pinnedWindow), config JSON, size slots. high
- WidgetConfig: type, provider, options JSON; secrets live in Keychain, not in config. high
- Settings: dock (size, spacing, hover, style, tone, indicator...), layout (scenario, position, delays), screens (mode, attached[], names), shortcuts, privacy. high
- DisplayRecord: stableId, name, lastSeen, attached, priority. medium
- DisplaySetup -> profile mapping (max 16, not exported). high
- Backup: timestamp, profiles, settings snapshot. medium
- `.cooldocklayout` export file (guess: JSON). low

## 7. Hard parts

1. Layout engine: hiding/relocating the macOS Dock, reveal zones, fullscreen/Mission Control/Spaces/multi-display recovery. The original's roadmap is full of bugs here.
2. Reserve Dock Space (Accessibility observers resizing other apps' windows).
3. Window previews + minimize/close effects (ScreenCaptureKit, Accessibility, permission handling).
4. Now Playing across Spotify/Music/YouTube/browsers on newer macOS (private framework locked down in 15.4).
5. Sensor widgets (temperature, Bluetooth battery) rely on private/undocumented APIs.
6. Permission UX (Accessibility, Screen Recording, Automation, Keychain) without constant prompts.

## 8. What cannot be cloned

Backgrounds.Supply wallpaper catalog (licensed), Appit licensing/portal/store, the other Appit apps, Kapoof animations, the original's artwork and name/branding, the user base and roadmap board. Use your own name and icons.

## 9. Size

~19 screens, 9 flows, ~8 core entities. Full parity: XL (a year-ish of solo work; original has had 3+ years and two developers). Useful personal version (dock + layout + profiles + ~20 widgets): M (a few weeks). Weekend spike: floating bar + pinned apps + running dots + 3 widgets: S.

## 10. How to build it free

Everything below costs $0. The one real limit is distribution (see "Gotchas").

| need | free choice | note |
| --- | --- | --- |
| IDE / language | Xcode + Swift + SwiftUI + AppKit (NSPanel) | free from Mac App Store |
| Starting point | Read, or fork, [Docky](https://github.com/josejuanqm/docky) (dock replacement with widgets, folders, window switcher, GPLv3, macOS 14+) | I could not read its LICENSE file directly; confirm before forking. GPL means your fork must stay GPL if you share it |
| Window previews | study [DockDoor](https://github.com/ejbills/DockDoor) (GPLv3, SwiftUI) | needs Accessibility + Screen Recording |
| System stats | study [exelban/Stats](https://github.com/exelban/stats) (MIT) | CPU, GPU, RAM, network, battery, Bluetooth, sensors |
| Now Playing | [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) | macOS 15.4 blocked direct MediaRemote use; adapter runs through /usr/bin/perl. Private API, may break again; I found no 2026 reports either way |
| Temperature | IOHID sensor reading, see [SwiftTempBar](https://github.com/WHYBBE/SwiftTempBar) and macmon | private APIs; sensor names differ per chip |
| Weather | [Open-Meteo](https://open-meteo.com/) | free, no key, under 10k calls/day, **non-commercial only**, CC BY attribution. Apple WeatherKit needs the paid program |
| Crypto | CoinGecko demo API key | free; documented limits conflict (30 vs 100/min; keyless about 5/min) |
| Stocks | not verified; evaluate Stooq / Finnhub free tier yourself | |
| Calendar/Reminders/Contacts/Photos | EventKit, Contacts, PhotoKit | needs usage-description strings |
| Hotkeys | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (SPM) | recorder UI included |
| Launch at login | SMAppService (system API) | |
| Updates | [Sparkle](https://sparkle-project.org/) (MIT) with appcast on GitHub Releases | |
| AI assistant | official [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) (Tier 1) | needs Swift 6.2+ / Xcode 26.2 per one source; non-sandboxed app |
| Describe a Change | Apple Foundation Models (on-device, no inference cost) | macOS 26, Apple Silicon, Apple Intelligence on |
| Custom Data | URLSession + Process for scripts | store tokens in Keychain |
| Backend | none | original is local-first with no cloud; copy that |

### Gotchas (read these)

- **Distribution is the only money wall.** Gatekeeper on other people's Macs needs a $99 Developer ID + notarization. For your own Mac it is free: run from Xcode, or share source so each person builds it themselves.
- **Permissions and signing (from experience, not verified here):** Accessibility / Screen Recording grants are tied to the app's code signature. Ad-hoc builds change signature each build, so macOS keeps asking again. Fix for free: make a self-signed code-signing certificate in Keychain Access and sign every build with it.
- No App Store: it needs Accessibility and Screen Recording, so it cannot be sandboxed.
- Private APIs (MediaRemote, IOHID, Dock internals) can break on any macOS release. Isolate each behind one protocol so a break kills one widget, not the app.
- Hiding the macOS Dock uses `defaults write com.apple.dock`; always restore on quit and ship Reset Layout early (the original learned this the hard way).

### Suggested build order

1. **Weekend spike (S):** borderless floating NSPanel, pinned apps, launch/focus, running dots, Reset Layout, restore-on-quit.
2. **MVP (M):** layouts (Fixed, Floating, Reveal Bottom), dock style + size, profiles, widget browser, ~10 widgets (clock, date, calendar, weather, now playing, system stats, battery, notes, clipboard, quick toggles), folders/stack, settings, launch at login.
3. **Power features:** window previews, Reserve Dock Space, multi-display, Custom Data, hotkeys/URL scheme, export/import.
4. **Integrations and extras:** Todoist/Linear/GitHub/Stripe style widgets, Home Assistant, AI usage, MCP assistant, window effects, localization.

## 11. What the changelog and roadmap say about priorities

Users keep asking for: window overlap handling, multi-monitor correctness, fullscreen behavior, music-widget accuracy, profile-wide settings, community-made widgets (top request, 15 votes), vertical dock, handoff/replace-native-dock. Build the layout engine carefully; that is where the original still struggles.

## 12. Reference screenshots (from cooldock.app, supplied by user 2026-12-20; reference only, never ship)

Files in `replica/screens/`:
- `site-01-hero-preview.png`: hero mock. Dark pill bar at the bottom of a frosted Mac screen: Clock (10:42, Wed Jun 17), Weather (26° Today + 3-day strip), 2x2 app cluster, progress ring (57), Now Playing (cover, title, artist, progress bar, prev/play/next).
- `site-02-apps-productivity-widgets.png`: 2x2 app cluster, audio-level circle, mic ring, volume slider (MacBook 58% + AirPods + Display buttons), todo list with due labels (Tomorrow / Overdue), calendar day tile with 2 events, CPU sparkline (34%), quick-contact action row (call / video / voice / message); timer with pause button, meeting tile with video-call button, stopwatch, Drink Water wave (every 30 min), month progress dot grid (60%), Focus 2/4 Pomodoro.
- `site-03-system-utility-widgets.png`: three rings (128 orange, 61 blue, 78 green with bolt), emoji grid, quick-toggle round buttons (Wi-Fi, Bluetooth, brightness, Focus, keyboard), voice memo with waveform + stop, Now Playing, Find files search; meeting-notes tile, screenshot buttons, downloads, clipboard history, color picker, converter (500 USD -> 436,03 EUR), wind compass (18 km/h SW, gusts), Search web.
- `site-04-founder-dev-widgets.png`: revenue ($12,450 last 30 days), visitors sparkline, Shopify (Sales / Orders / AVG with % change), YouTube + X followers, AI token usage (1.2M, cost line), GitHub contribution grid with streak, Resend (sent / delivered %), Dub (clicks / leads / sales).

### Design notes to copy as patterns (not as assets)
- Bar: near-black rounded pill, tiles slightly lighter with subtle border, about 16-20 pt corner radius, uniform tile height; widths come in 1 / 2 / 3 "slots".
- Type: SF-style, bold large numerals, tiny gray caption under each number ("last 7d", "net revenue").
- Color: one accent per widget (orange timer, blue water, green battery, red record/Focus). Everything else monochrome.
- Display patterns reused across widgets: ring with number, sparkline, dot grid, label/value rows with green-up arrows for change. Build these 4 once and every data widget becomes cheap.
- Hero shows the bar over a frosted desktop with the MacBook notch; actual app is just the bar.
