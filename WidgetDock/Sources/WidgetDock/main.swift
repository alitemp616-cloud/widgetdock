import AppKit
import Combine
import SwiftUI

// `WidgetDock --selftest` checks the pure parsing, settings and profile logic, then exits.
if CommandLine.arguments.contains("--selftest") {
    let n = notchRect(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), top: 32, left: 646, right: 645)!
    precondition(n == CGRect(x: 646, y: 924, width: 179, height: 32), "notch sits between the two menu bar areas")
    precondition(notchRect(screen: CGRect(x: 0, y: 0, width: 1920, height: 1080), top: 0, left: 0, right: 0) == nil, "no notch on an external display")
    let big = CGRect(x: 535, y: 848, width: 400, height: 108)
    precondition(notchShouldOpen(mouse: CGPoint(x: 735, y: 956), notch: n, expanded: big, open: false), "pointer pushed to the very top opens it")
    precondition(!notchShouldOpen(mouse: CGPoint(x: 560, y: 940), notch: n, expanded: big, open: false), "beside the notch stays closed")
    precondition(notchShouldOpen(mouse: CGPoint(x: 560, y: 870), notch: n, expanded: big, open: true), "stays open over the panel")
    precondition(!notchShouldOpen(mouse: CGPoint(x: 735, y: 800), notch: n, expanded: big, open: true), "leaving closes it")
    precondition(countdown(0) == "0:00" && countdown(64.2) == "1:05" && countdown(3600) == "1:00:00", "countdown rounds up")
    precondition(closedNotchWidth(179, hud: false, timer: false, music: false) == 179 && closedNotchWidth(179, hud: true, timer: true, music: true) == 375 && closedNotchWidth(179, hud: false, timer: true, music: true) == 307, "message beats timer beats music")
    precondition(batteryAlert(was: (50, false), now: (50, true)) == "Plugged in" && batteryAlert(was: (21, false), now: (20, false)) == "Low battery" && batteryAlert(was: (20, false), now: (19, false)) == nil && batteryAlert(was: (21, true), now: (20, true)) == nil, "battery alerts fire once, on change")
    MainActor.assumeIsolated {
        let t = NotchTimer(), t0 = Date(timeIntervalSince1970: 0)
        t.start(minutes: 1, at: t0); precondition(t.active && t.remaining(at: t0.addingTimeInterval(20)) == 40)
        t.togglePause(at: t0.addingTimeInterval(20)); precondition(t.remaining(at: t0.addingTimeInterval(500)) == 40 && !t.finish(at: t0.addingTimeInterval(500)), "paused timers hold still")
        t.togglePause(at: t0.addingTimeInterval(500)); t.addMinute(); precondition(!t.finish(at: t0.addingTimeInterval(599)) && t.finish(at: t0.addingTimeInterval(600)) && !t.finish(at: t0.addingTimeInterval(601)) && !t.active, "finishes once")

        let board = NSPasteboard(name: .init("widgetdock.selftest")), clips = Clipboard(board: board)
        @MainActor func put(_ s: String, type: NSPasteboard.PasteboardType? = nil) { board.clearContents(); board.setString(s, forType: .string); if let type { board.addTypes([type], owner: nil); board.setString("", forType: type) }; clips.record() }
        put("first"); put("second"); put("first")
        precondition(clips.clips.map(\.label) == ["first", "second"], "a repeat moves to the top instead of piling up")
        put("hunter2", type: .init("org.nspasteboard.ConcealedType")); precondition(!clips.clips.contains { $0.label == "hunter2" }, "passwords are never kept")
        clips.copy(clips.clips[1]); precondition(board.string(forType: .string) == "second" && clips.clips.first?.label == "second", "an old copy comes back")
        for i in 0..<30 { put("n\(i)") }; precondition(clips.clips.count == Clipboard.limit)
        board.releaseGlobally()

        let sd = UserDefaults(suiteName: "widgetdock.selftest.shelf")!; sd.removePersistentDomain(forName: "widgetdock.selftest.shelf")
        let shelf = Shelf(defaults: sd), app = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        shelf.add([app, app, URL(string: "https://example.com")!]); precondition(shelf.files == [app] && Shelf(defaults: sd).files == [app], "shelf keeps files once, and remembers them")
        shelf.clear(); precondition(Shelf(defaults: sd).files.isEmpty)
        sd.removePersistentDomain(forName: "widgetdock.selftest.shelf")
    }
    precondition(dockCollides(dock: CGRect(x: 200, y: 10, width: 1000, height: 69), bar: CGRect(x: 400, y: 0, width: 600, height: 96)), "shown Dock overlaps the bar")
    precondition(!dockCollides(dock: CGRect(x: 200, y: -69, width: 1000, height: 69), bar: CGRect(x: 400, y: 0, width: 600, height: 96)), "hidden Dock is below the screen")
    precondition(barCoversText(field: CGRect(x: 0, y: 0, width: 400, height: 30), caret: nil, bar: CGRect(x: 100, y: 20, width: 50, height: 50)), "address bar under the bar")
    precondition(!barCoversText(field: CGRect(x: 0, y: 0, width: 400, height: 30), caret: nil, bar: CGRect(x: 100, y: 200, width: 50, height: 50)), "field far from the bar")
    let page = CGRect(x: 0, y: 0, width: 1000, height: 800)
    precondition(!barCoversText(field: page, caret: CGRect(x: 100, y: 700, width: 2, height: 16), bar: CGRect(x: 100, y: 0, width: 800, height: 90)), "big text area: the caret is far from the bar")
    precondition(barCoversText(field: page, caret: CGRect(x: 100, y: 60, width: 2, height: 16), bar: CGRect(x: 100, y: 0, width: 800, height: 90)), "big text area: typing right above the bar")
    let site = #"{"ok":true,"updatedAt":1,"data":{"settings":{"goalMode":"habits","goalN":2},"habits":[{"id":"a","type":"check","sched":{"perDay":2}},{"id":"b","type":"duration","target":30},{"id":"c","type":"avoid","avoidStyle":"limit","limit":1},{"id":"d","type":"milestone"}],"logs":{"a":{"2026-12-20":{"v":2},"2026-12-21":{"v":1}},"b":{"2026-12-20":{"v":45},"2026-12-21":{"v":10}},"c":{"2026-12-21":{"v":0},"2026-12-19":{"v":5}},"d":{"2026-12-21":{"done":true}}}}}"#
    let live = try! parseLive(Data(#"{"five_hour":{"utilization":37.5,"resets_at":"2026-12-21T18:00:00.123456+00:00"},"seven_day":{"utilization":64,"resets_at":null},"extra_usage":{}}"#.utf8))
    precondition(live.five == 0.375 && live.week == 0.64 && live.weekReset == nil && abs(live.fiveReset!.timeIntervalSince(ISO8601DateFormatter().date(from: "2026-12-21T18:00:00+00:00")!) - 0.123) < 0.01, "live usage parses percent and dates")
    precondition((try? parseLive(Data("{}".utf8))) == nil, "not a usage reply")
    precondition(Item(kind: .apps, config: ["apps": "a,b"]).size == .m && Item(kind: .apps).size == .s && Item(kind: .apps, config: ["apps": "a,b,c"]).size == .s, "apps keep their old layout by default")
    precondition(Item(kind: .nowPlaying).size == .xl && Item(kind: .clock).size == .m && Item(kind: .dayProgress).size == .s, "defaults keep today's look")
    precondition(Item(kind: .clock, config: ["size": "xl"]).size == .m && Item(kind: .volume, config: ["size": "s"]).size == .m && Item(kind: .claude, config: ["size": "l"]).size == .l, "unsupported sizes fall back")
    let names = installedApps().map(\.name)
    precondition(names.contains("Finder") && names.contains("Safari"), "Finder (CoreServices) and top-level apps are listed")
    precondition(FileManager.default.fileExists(atPath: "/Applications/downloaded/Claude.app") == names.contains("Claude"), "apps in subfolders are listed")
    MainActor.assumeIsolated {
        precondition((try? HabitModel.parseSite(Data(site.utf8))) == ["2026-12-20", "2026-12-21"], "site goal days: 12-20 has two done, 12-21 has c and d, 12-19 has none")
        precondition((try? HabitModel.parseSite(Data("[]".utf8))) == nil, "not the site's JSON")
        let np = NowPlayingModel()
        np.handle(Data(#"{"title":"Song","artist":"A","bundle":"com.apple.Music","playing":true,"duration":200,"elapsed":12.5,"artKey":"k","art":""}"#.utf8))
        precondition(np.track?.title == "Song" && np.track?.playing == true && np.track?.duration == 200, "helper JSON decodes")
        let t = np.track!; precondition(t.position(at: t.received.addingTimeInterval(10)) == 22.5 && t.position(at: t.received.addingTimeInterval(500)) == 200, "position advances while playing and stops at the end")
        np.handle(Data(#"{"none":true}"#.utf8)); precondition(np.track == nil, "nothing playing")
        np.handle(Data(#"{"title":"","artist":"","bundle":"x","playing":false,"duration":60,"elapsed":5,"artKey":"j"}"#.utf8)); precondition(np.track?.title == "" && np.track?.position(at: Date()) == 5, "title-less media (QuickTime) still shows")
        precondition(appName(forBundle: "com.apple.Music.helper.x") == "Music", "helper bundle ids resolve to the parent app")
    }
    precondition(weatherSymbol(0) == "sun.max.fill" && weatherSymbol(63) == "cloud.rain.fill" && weatherSymbol(999) == "cloud.fill")
    precondition(snapped(origin: NSPoint(x: 508, y: 14), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: true) == NSPoint(x: 500, y: 0))
    precondition(snapped(origin: NSPoint(x: 560, y: 60), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: true) == NSPoint(x: 560, y: 60), "far away: no snap")
    precondition(snapped(origin: NSPoint(x: 508, y: 14), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: false) == NSPoint(x: 508, y: 14), "snap off")
    MainActor.assumeIsolated {
        let d = UserDefaults(suiteName: "widgetdock.selftest")!; d.removePersistentDomain(forName: "widgetdock.selftest")
        let s = Store(defaults: d)
        precondition(s.profiles.count == 1 && s.active.items.count == 5)
        s.delete(s.activeID); precondition(s.profiles.count == 1, "last profile must stay")
        let first = s.activeID
        s.newProfile(); precondition(s.profiles.count == 2 && s.activeID != first && s.active.items.isEmpty)
        s.add(.clock); s.add(.weather); s.move(s.active.items[1].id, by: -1)
        precondition(s.active.items.map(\.kind) == [.weather, .clock])
        s.move(s.active.items[0].id, by: -1); precondition(s.active.items.count == 2, "move past the edge is a no-op")
        s.rename(s.activeID, String(repeating: "x", count: 40)); precondition(s.active.name.count == 24)
        precondition(Store(defaults: d).active.items.map(\.kind) == [.weather, .clock], "profiles persist")
        // per-widget config persists; old CPU/Memory/Battery widgets fold into one Stats widget
        let w = s.active.items[0].id; s.setConfig(w, "city", "Paris"); s.setConfig(w, "source", "wttr")
        precondition(Store(defaults: d).active.items[0].config["city"] == "Paris", "widget config persists")
        s.toggleDay(w, "2026-12-01"); s.toggleDay(w, "2026-12-02"); s.toggleDay(w, "2026-12-01")
        precondition(s.item(w)?.list("done") == ["2026-12-02"], "toggling a day twice clears it")
        let old = Store.migrated([Profile(name: "x", items: [Item(kind: .clock), Item(kind: .cpu), Item(kind: .memory), Item(kind: .nowPlaying), Item(kind: .battery)])])[0].items
        precondition(old.map(\.kind) == [.clock, .stats, .nowPlaying] && old[1].list("metrics") == ["cpu", "ram", "battery"], "legacy widgets become one Stats widget")
        let legacyJSON = #"[{"id":"\#(UUID().uuidString)","name":"Old","items":[{"id":"\#(UUID().uuidString)","kind":"clock"}]}]"#
        d.set(legacyJSON.data(using: .utf8), forKey: "profiles.v1"); precondition(Store(defaults: d).active.items.first?.config == [:], "profiles saved before widget settings still load")
        d.removeObject(forKey: "profiles.v1")
        let own = Store(defaults: d), dock = own.active.items
        own.add(.clock, toNotch: true)
        precondition(own.notchItems.map(\.kind) == [.claude, .stats, .clock] && own.active.items == dock, "the notch has its own widgets")
        let c = own.notchItems[2].id
        own.setConfig(c, "size", "l"); own.move(c, by: -1)
        precondition(own.isInNotch(c) && Store(defaults: d).notchItems[1].config["size"] == "l", "notch widgets are edited and remembered")
        own.remove(c); precondition(own.notchItems.count == 2 && own.active.items == dock)
        own.remove(own.notchItems[0].id); own.remove(own.notchItems[0].id); precondition(Store(defaults: d).notchItems.isEmpty, "an emptied notch stays empty")
        precondition(streak(["2026-12-20", "2026-12-19", "2026-12-17"], today: Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21))!) == 2, "streak counts back from yesterday")
        precondition(try! HabitModel.parse(Data(#"{"done":["2026-12-05T10:00:00Z", 7, "bad"]}"#.utf8), now: Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21))!) == ["2026-12-05", "2026-12-07"], "habit sync formats")
        precondition(HabitModel.allowed("http://example.com/x") == nil && HabitModel.allowed("https://example.com/x") != nil && HabitModel.allowed("http://localhost:3000/x") != nil, "sync URLs must be https")
        precondition(wwoSymbol(113) == "sun.max.fill" && wwoSymbol(338) == "snowflake")
        // Claude usage: parse one transcript line, then 5-hour blocks
        let line = #"{"type":"assistant","message":{"id":"msg_01A","usage":{"input_tokens":2,"cache_creation_input_tokens":100,"cache_read_input_tokens":9999,"output_tokens":30}},"requestId":"req_1","timestamp":"2026-12-20T20:36:43.920Z"}"#
        let parsed = parseUsageLine(line)
        precondition(parsed?.entry.tokens == 132 && parsed?.key == "01A|req_1", "cache reads are not counted")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000), n = summarize([UsageEntry(time: t0.addingTimeInterval(-9 * 3600), tokens: 5), UsageEntry(time: t0.addingTimeInterval(-3600), tokens: 10), UsageEntry(time: t0.addingTimeInterval(-60), tokens: 20)], now: t0)
        precondition(n.sessionTokens == 30 && n.weekTokens == 35 && n.sessionEnds != nil, "5-hour block ignores older sessions")
        precondition(summarize([UsageEntry(time: t0.addingTimeInterval(-7 * 3600), tokens: 5)], now: t0).sessionTokens == 0, "expired session shows 0")
        for _ in 0..<10 { s.newProfile() }; precondition(s.profiles.count == 8)
        let gone = s.activeID; s.delete(gone); precondition(s.activeID != gone)

        let st = Settings(defaults: d)
        precondition(st.scale == 1 && st.pinnedApps == Settings.defaultPins && st.snap)
        precondition(st.preset == .glass); st.preset = .ember; precondition(Settings(defaults: d).preset == .ember, "preset persists")
        d.set("nonsense", forKey: "preset"); precondition(Settings(defaults: d).preset == .glass, "unknown preset falls back")
        precondition(st.accent(.blue) == .orange && st.accent(.red) == .red, "ember tints rings, low battery stays red"); st.resetAppearance(); precondition(st.preset == .glass)
        st.scale = 5; precondition(st.scale == 1.4); st.scale = 0; precondition(st.scale == 0.7)
        st.spacing = -3; precondition(st.spacing == 2)
        st.unpin("com.apple.mail"); st.pin("com.apple.Safari"); precondition(st.pinnedApps.count == 3, "no duplicate pins")
        st.pin("a"); st.pin("b"); precondition(st.pinnedApps.count == 4 && st.pinnedApps.last == "a", "max 4 pins")
        st.movePin("a", by: 1); precondition(st.pinnedApps.last == "a", "move past the edge is a no-op")
        precondition(Settings(defaults: d).pinnedApps == st.pinnedApps && Settings(defaults: d).scale == 0.7, "settings persist")
        d.removePersistentDomain(forName: "widgetdock.selftest")
    }
    print("selftest ok"); exit(0)
}

/// Magnetic snap: pulls the bar to the horizontal middle and to the bottom edge when within `threshold` points.
func snapped(origin o: NSPoint, width: CGFloat, in vf: NSRect, threshold: CGFloat, on: Bool) -> NSPoint {
    guard on else { return o }
    var p = o
    let centerX = vf.midX - width / 2
    if abs(p.x - centerX) < threshold { p.x = centerX }
    if abs(p.y - vf.minY) < threshold { p.y = vf.minY }
    return p
}

/// Accepts the first click even though the panel never becomes the active window.
final class ClickThroughHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!
    var host: ClickThroughHost<BarView>!
    var statusItem: NSStatusItem!
    var fade: TextFade!
    var dockSwap: DockSwap!
    var notch: NotchController!

    /// Menu-bar version of the app icon: a pill with three tiles, as a template image so macOS tints it.
    static func menuBarGlyph() -> NSImage {
        let img = NSImage(size: NSSize(width: 20, height: 14), flipped: false) { _ in
            NSColor.black.setStroke(); NSColor.black.setFill()
            let pill = NSBezierPath(roundedRect: NSRect(x: 1, y: 1.5, width: 18, height: 11), xRadius: 4.5, yRadius: 4.5)
            pill.lineWidth = 1.4; pill.stroke()
            for i in 0..<3 { NSBezierPath(roundedRect: NSRect(x: 3.6 + CGFloat(i) * 4.9, y: 4.3, width: 3.6, height: 5.4), xRadius: 1.2, yRadius: 1.2).fill() }
            return true
        }
        img.isTemplate = true
        return img
    }
    let popover = NSPopover()
    var bag = Set<AnyCancellable>()

    /// Clicking the app's icon in the macOS Dock (or opening it again) shows the Widgets window; there is nothing else to bring forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { Browser.show(); return false }

    func applicationDidFinishLaunching(_ n: Notification) {
        host = ClickThroughHost(rootView: BarView())
        host.sizingOptions = [.intrinsicContentSize] // no window min/max constraints; the panel is sized in fit()
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: barSize()),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = .floating; panel.hidesOnDeactivate = false; panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        resetPosition(onlyIfUnsaved: true)
        panel.orderFrontRegardless()
        if CommandLine.arguments.contains("--ax-status") { fputs("accessibility trusted: \(AXIsProcessTrusted())\n", stderr) } // debug
        if CommandLine.arguments.contains("--open-browser") { Browser.show() } // handy for testing
        if CommandLine.arguments.contains("--usage") { ClaudeUsage.shared.start(); DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print(ClaudeUsage.shared.numbers); print("live:", ClaudeUsage.shared.live as Any, ClaudeUsage.shared.liveNote); exit(0) } } // debug
        if CommandLine.arguments.contains("--open-settings") { Windows.show("settings", title: "WidgetDock Settings", size: NSSize(width: 680, height: 480), SettingsView()) }

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in self?.didMove() }
        // Widgets, profiles and the Size setting change the bar's size; re-fit, staying centered and bottom-anchored.
        Task { @MainActor in
            Publishers.Merge(Store.shared.objectWillChange, Settings.shared.objectWillChange)
                .debounce(for: .milliseconds(80), scheduler: RunLoop.main).sink { [weak self] in self?.fit() }.store(in: &self.bag)
        }
        for delay in [0.3, 1.0] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.fit() } } // first layout
        nc.addObserver(forName: .resetBarPosition, object: nil, queue: .main) { [weak self] _ in self?.resetPosition(onlyIfUnsaved: false) }

        Task { @MainActor in
            self.notch = NotchController()
            Publishers.CombineLatest(Settings.shared.$notch, Settings.shared.$clipboardHistory).sink { [weak self] on, history in self?.notch.apply(enabled: on, history: history) }.store(in: &self.bag)
            self.fade = TextFade(panel: self.panel)
            self.dockSwap = DockSwap(panel: self.panel)
            Settings.shared.$avoidDock.sink { [weak self] on in self?.dockSwap.apply(enabled: on) }.store(in: &self.bag)
            Settings.shared.$fadeOverText.sink { [weak self] on in self?.fade.apply(enabled: on) }.store(in: &self.bag)
        }
        Task { @MainActor in
            let s = Settings.shared
            Publishers.CombineLatest(s.$hideShortcut, s.$profileShortcuts).sink { [weak self] toggle, profiles in
                Hotkeys.shared.apply(toggle: toggle, profiles: profiles,
                    onToggle: { [weak self] in if self?.panel.isVisible == true { self?.panel.orderOut(nil) } else { self?.panel.orderFrontRegardless() } },
                    onProfile: { i in let ps = Store.shared.profiles; if ps.indices.contains(i) { Store.shared.activeID = ps[i].id } })
            }.store(in: &self.bag)
        }

        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: MenuView(
            close: { [weak self] in self?.popover.performClose(nil) },
            reset: { [weak self] in self?.resetPosition(onlyIfUnsaved: false) }))
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "WidgetDockStatusItem"
        statusItem.button?.image = Self.menuBarGlyph()
        statusItem.button?.setAccessibilityLabel("WidgetDock")
        statusItem.button?.target = self; statusItem.button?.action = #selector(togglePopover)
    }

    func didMove() {
        if MainActor.assumeIsolated({ dockSwap?.moving == true || dockSwap?.ducked == true }) { return } // sliding for the Dock: not a user move
        if let vf = (panel.screen ?? NSScreen.main)?.visibleFrame {
            let p = MainActor.assumeIsolated {
                snapped(origin: panel.frame.origin, width: panel.frame.width, in: vf, threshold: 24, on: Settings.shared.snap)
            }
            if p != panel.frame.origin { panel.setFrameOrigin(p) }
        }
        let o = panel.frame.origin
        UserDefaults.standard.set([o.x, o.y], forKey: "origin")
    }

    func barSize() -> CGSize {
        let f = host.fittingSize, k = MainActor.assumeIsolated { CGFloat(Settings.shared.scale) }
        return CGSize(width: f.width * k, height: f.height * k)
    }

    func fit() {
        let size = barSize()
        guard size.width > 1, size.height > 1, abs(size.width - panel.frame.width) > 0.5 || abs(size.height - panel.frame.height) > 0.5 else { return }
        if MainActor.assumeIsolated({ dockSwap?.ducked == true }) { MainActor.assumeIsolated { dockSwap.resizeHome(to: size) }; return } // off-screen: resize where it will return
        var f = panel.frame
        f.origin.x -= (size.width - f.width) / 2
        f.size = size
        panel.setFrame(f, display: true)
        didMove() // keeps the snap and saved position in step with the new size
    }

    @objc func togglePopover() {
        guard let b = statusItem.button else { return }
        if popover.isShown { popover.performClose(nil) } else {
            popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Default: bottom center, just above the macOS Dock. A saved position is used only if it is still on a screen.
    func resetPosition(onlyIfUnsaved: Bool) {
        if onlyIfUnsaved, let s = UserDefaults.standard.array(forKey: "origin") as? [Double], s.count == 2 {
            let p = NSPoint(x: s[0], y: s[1])
            if NSScreen.screens.contains(where: { $0.frame.contains(p) }) { panel.setFrameOrigin(p); return }
        }
        let vf = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameOrigin(NSPoint(x: vf.midX - panel.frame.width / 2, y: vf.minY))
        UserDefaults.standard.removeObject(forKey: "origin")
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
