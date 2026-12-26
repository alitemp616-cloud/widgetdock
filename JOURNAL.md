## 2026-12-20 · CoolDock feature recon
Goal: list every feature of cooldock.app (macOS second-dock app) and find a free way to build a version of it
Decision: read public pages only (site, 21 docs pages, changelog, roadmap); recommend building in Swift/SwiftUI and studying Docky, DockDoor and Stats (open source) rather than starting blind
Stuck → solved: free builds can't be notarized (needs $99); build locally or share source, and sign with a self-signed cert so permissions stick
Shipped: replica/recon.md (screens, flows, data model, free-stack table, build order) and replica/features.csv (about 110 features, clone=no)

## 2026-12-20 · Reference screenshots
Goal: get website screenshots into replica/screens/
Stuck → solved: this Mac has no Chrome, so the screenshot tool couldn't save files; user captured 4 screenshots themselves, saved to replica/screens/ and described in recon.md section 12
Shipped: 4 reference PNGs, design notes, 3 more feature rows; the user's screen recording was gone from its temp folder, so it still needs re-saving

## 2026-12-20 · First build: WidgetDock
Goal: build a working version from the recon and screenshots, free
Decision: SwiftPM executable bundled into a .app by build.sh (no Xcode project), signed with the free Apple Development identity so permissions persist; Music/Spotify via AppleScript instead of the private MediaRemote API
Stuck → solved: two methods named resetPosition clashed in #selector, renamed the menu one
Shipped: WidgetDock/ floating bar with clock, weather (Open-Meteo), 4 pinned apps with running dots, CPU ring, battery ring, Now Playing, menu bar item (reset position, launch at login, quit); builds, selftest passes, runs. Clicks and Now Playing not yet tried by hand

## 2026-12-20 · Widget browser and profiles
Goal: add a widget browser and profiles to WidgetDock
Decision: profiles stored as JSON in UserDefaults (max 8, one must remain); menu bar icon opens a custom popover and the browser uses buttons, not native menus/pickers, per the no-native-dropdown rule
Stuck → solved: tile timers kept running after a widget was removed; a shared poll() helper stops them when the tile's model is released
Shipped: browser window (search, add, reorder, remove, profile create/rename/delete), profile tabs on the bar, bar resizes itself, 3 new tiles (memory, day progress, month dots); selftest covers profile logic. Not tried by clicking

## 2026-12-20 · Settings, snap, DMG, GitHub
Goal: add a Settings window, snap-to-center/bottom while dragging, a DMG, and put the code on GitHub
Decision: Settings has General, Appearance, Apps, Shortcuts panes with custom controls (no native pickers); hotkeys via Carbon RegisterEventHotKey (no permission needed); repo is private and leaves out replica/screens (the original site's screenshots)
Stuck → solved: clamping inside a @Published didSet recursed forever (crash in selftest), now only reassigns when out of range; measuring the bar with GeometryReader returned 0 so the panel stayed 28pt wide, now the panel is fittingSize times the Size setting
Shipped: Settings window, hide/show and profile hotkeys, snap, dist/WidgetDock.dmg (unnotarized), README, repo pushed

## 2026-12-21 · Icon, menu bar glyph, glass look
Goal: app icon, menu bar icon, and a less plain look (user shared another app as a style reference)
Decision: frosted-glass plate with a warm-to-cool tint, glossy gradient tiles, glowing rings, rounded numerals; made in SwiftUI only, no extra assets
Stuck → solved: menu bar icon exists but a menu bar manager (Thaw) hides new items, so the user must Cmd-drag it out of the hidden section; shadow bigger than the 14pt panel margin got clipped, now 8pt
Shipped: AppIcon.icns (make-icon.swift), template menu bar glyph, glass bar, reinstalled in /Applications

## 2026-12-21 · Style presets
Goal: let the user pick a look for the bar
Decision: five presets (Glass, Ember, Aurora, Midnight, Plain) as one enum holding tint, darkness, gloss and an optional ring color; picked with custom preview cards in Settings > Appearance (no native dropdown); the old Style row became "Light or dark"
Shipped: presets persist, Reset Appearance returns to Glass, selftest covers persistence, bad values and the red low-battery exception

## 2026-12-21 · Themed windows, white icon
Goal: Settings looked like plain Apple grey; wanted something unique, custom text boxes, and a white app icon
Decision: one Theme.swift (aubergine background with orange/violet/teal glows, glass cards, orange-to-coral accent) and custom controls everywhere: switch, slider, text field, buttons, sidebar; windows use a transparent title bar; icon tile is white with a dark bar so it still reads
Shipped: Settings, Widgets & Profiles and the menu popover share the look; no native Toggle/Slider/TextField/Button styles left in them (the text field still edits through a plain NSTextField, only the box is custom)

## 2026-12-21 · Editable widgets, Stats, habit tracker, Claude usage
Goal: right-click a widget to edit it (1-4 apps, combined stats, weather source, habit tracker tied to a website) and add a Claude usage widget like Pulse
Decision: each bar widget now has its own config dictionary; the editor is a custom popover (no native context menu); CPU/Memory/Battery merged into one Stats widget (old profiles migrate); Claude usage is computed from Claude Code's local logs since there is no public plan-limit API, so limits are user-set with a "Use now" calibrate button
Stuck → solved: first Claude log scan reads about 1 GB (6 s CPU in the background), after that each file is read from where it ended; duplicate log lines per message are de-duplicated by message id
Shipped: Apps (1-4), Stats (CPU, RAM, memory GB, disk, battery, Wi-Fi), Weather (city + Open-Meteo or wttr.in), Habit Tracker (tap days, optional read-only website sync), Claude Usage; the Apps pane in Settings moved into the widget editor

## 2026-12-21 · Now Playing from anything, volume and brightness
Goal: Now Playing should show whatever is playing (browser tab titles, any app) with track skip, 10-second skip and play/pause; add volume and brightness widgets
Decision: public APIs can't read other apps' media, so a small Objective-C helper runs inside /usr/bin/perl (Apple-signed, the only way MediaRemote answers on macOS 15.4+) and talks JSON over stdin/stdout; the old AppleScript Music/Spotify code is gone. Volume uses CoreAudio, brightness the private DisplayServices (built-in display only)
Stuck → solved: a SwiftUI drag gesture on the bar's sliders also dragged the whole panel; fixed with an AppKit view that refuses window dragging; QuickTime media has no title so the tile falls back to the app name; seeking could only be proven with QuickTime (the paused browser clip ignored it)
Shipped: Now Playing for any source with 5 controls, Volume and Brightness widgets, helper built and signed by build.sh

## 2026-12-21 · Habit site sync and fade over text
Goal: point the Habit Tracker at the user's Habit Journal site (everyone has their own account) and make the bar see-through when it covers a URL bar or typing
Decision: the site only gives data to a Bearer API key, so each person pastes a read-only key (kept in the Keychain) and a day counts when their daily goal is met; the fade reads the focused field through Accessibility and is a Settings toggle
Stuck → solved: the system-wide focused-element lookup kept failing (cannotComplete), asking the frontmost app instead works; tested sync against a local fake server and the fade with TextEdit
Shipped: key-based habit sync, "Fade over text fields" (0.12 opacity, clicks pass through) with selftests for both

## 2026-12-21 · Real Claude usage numbers
Goal: stop making people type Claude limits; show the real 5-hour and weekly percentages like Pulse does
Decision: read the login Claude Code keeps in the Keychain (read-only; never refresh it, that could sign Claude Code out) and call Anthropic's undocumented oauth/usage endpoint every 5 min; keep the log-based estimate as the fallback
Stuck → solved: this Mac's stored login expired 5 days ago (the Code desktop app doesn't renew it), so the live path got 401; only the parser is unit-tested, the live reply was never seen
Shipped: live-or-estimate Claude tile and editor text that says which one is showing and why

## 2026-12-21 · Swap with the macOS Dock
Goal: when the auto-hiding Dock comes up the bar goes down, and comes back when the Dock hides (a CoolDock feature)
Decision: read the Dock's AXList frame through Accessibility (the window list never changes when the Dock auto-shows) and slide the bar below the screen while it overlaps; only for auto-hide Docks, with a Settings toggle
Stuck → solved: moving the cursor with CGWarp doesn't reveal the Dock, posted mouseMoved events at the bottom edge do; didMove/fit had to ignore the slide so the saved position and size stay right
Shipped: bar y 860 → 960 (off screen) when the Dock is up and back to 860 when it hides, checked on this Mac

## 2026-12-21 · Apps missing from the picker
Goal: Finder and Claude weren't offered in the Apps widget's picker
Decision: scan /Applications, /System/Applications and ~/Applications three folders deep, add Finder (it lives in CoreServices) and every running app; list up to 300 instead of 40 when not searching
Stuck → solved: a FileManager enumerator silently skips symlinked apps like Safari.app, so the scan uses contentsOfDirectory; the selftest caught it
Shipped: Finder, Claude (in /Applications/downloaded) and symlinked apps are pickable

## 2026-12-21 · Widget sizes (S / M / L / XL)
Goal: Apple-style sizes: small is a square block, medium wider, now playing the biggest; every widget can have several
Decision: one `size` key in each widget's config, each kind lists the sizes it supports and keeps today's look as the default (apps: by app count); sizes are tile widths at the same 56pt height, so the bar stays one row; picked with an S/M/L/XL control at the top of the right-click editor
Stuck → solved: nothing broke; checked every kind at every size on screen, and the selftest covers defaults and unsupported sizes falling back
Shipped: sizes for Clock, Weather, Apps, Stats, Claude Usage, Now Playing, Habit, Day Progress, Volume, Brightness

## 2026-12-26 · Notch, first version
Goal: hovering the notch should expand it like Boring Notch; build the shell first, add features later
Decision: own code (Boring Notch is GPL, ours is MIT): a fixed panel above the menu bar that ignores the mouse while closed, pointer polled every 80 ms, Now Playing tile inside, on by default with a Settings toggle
Stuck → solved: the hover test showed Notchy, already running, drawing its own notch underneath ours; only one notch app should run
Shipped: the notch opens on hover and closes on leave, checked on the real notch (179 x 32 pt)

## 2026-12-26 · Notch features
Goal: file shelf, music beside the notch, volume/brightness, calendar, clipboard history, battery alerts, widgets, timer; remove the other notch app
Decision: tabs inside the open notch, small wings when closed; clipboard history in memory only, skipping private copies; calendar asks only on a button press; Notchy moved to the Trash
Stuck → solved: moving the real pointer to test fought with Ali using the Mac; added `--notch <tab|volume|battery|running>` to hold a state and screenshot just that window
Shipped: all eight features; tab and timer buttons and the volume message checked, file drag and calendar permission not yet tried

## 2026-12-26 · Separate widgets for dock and notch
Goal: choose some widgets for the dock and others for the notch
Decision: the notch has its own saved list (one for all profiles), edited with the same window (Dock | Notch switch) and right-click editor; its widgets stay loaded while hidden so they never open half-empty
Shipped: add, right-click edit and remove widgets in the notch without touching the dock

## 2026-12-26 · Dock and Notch in the sidebar, profiles in Settings
Goal: tuck profiles away and make the widget window about dock versus notch
Decision: profiles moved to a Profiles page in Settings; the widget window's sidebar is now Dock and Notch, replacing the small switch
Shipped: add, rename, pick and delete profiles from Settings; menu item renamed to Widgets

## 2026-12-26 · Pinned to the macOS Dock
Goal: keep WidgetDock in the macOS Dock
Decision: added it to the Dock's pinned apps; opening the app while it runs now shows the Widgets window, so the icon does something
Shipped: WidgetDock is in the Dock
