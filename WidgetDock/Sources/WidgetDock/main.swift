import AppKit
import Combine
import SwiftUI

// `WidgetDock --selftest` checks the pure parsing, settings and profile logic, then exits.
if CommandLine.arguments.contains("--selftest") {
    let spotify = parseTrack("playing\tSong\tArtist\t12,5\t200000\thttps://x/y.jpg", app: "Spotify")
    precondition(spotify?.title == "Song" && spotify?.playing == true && spotify?.position == 12.5 && spotify?.duration == 200)
    precondition(parseTrack("stopped", app: "Music") == nil)
    precondition(parseTrack("paused\tA\tB\t1\t60", app: "Music")?.duration == 60)
    precondition(weatherSymbol(0) == "sun.max.fill" && weatherSymbol(63) == "cloud.rain.fill" && weatherSymbol(999) == "cloud.fill")
    precondition(snapped(origin: NSPoint(x: 508, y: 14), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: true) == NSPoint(x: 500, y: 0))
    precondition(snapped(origin: NSPoint(x: 560, y: 60), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: true) == NSPoint(x: 560, y: 60), "far away: no snap")
    precondition(snapped(origin: NSPoint(x: 508, y: 14), width: 1000, in: NSRect(x: 0, y: 0, width: 2000, height: 900), threshold: 24, on: false) == NSPoint(x: 508, y: 14), "snap off")
    MainActor.assumeIsolated {
        let d = UserDefaults(suiteName: "widgetdock.selftest")!; d.removePersistentDomain(forName: "widgetdock.selftest")
        let s = Store(defaults: d)
        precondition(s.profiles.count == 1 && s.active.items.count == 6)
        s.delete(s.activeID); precondition(s.profiles.count == 1, "last profile must stay")
        let first = s.activeID
        s.newProfile(); precondition(s.profiles.count == 2 && s.activeID != first && s.active.items.isEmpty)
        s.add(.clock); s.add(.cpu); s.move(s.active.items[1].id, by: -1)
        precondition(s.active.items.map(\.kind) == [.cpu, .clock])
        s.move(s.active.items[0].id, by: -1); precondition(s.active.items.count == 2, "move past the edge is a no-op")
        s.rename(s.activeID, String(repeating: "x", count: 40)); precondition(s.active.name.count == 24)
        precondition(Store(defaults: d).active.items.map(\.kind) == [.cpu, .clock], "profiles persist")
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
        if CommandLine.arguments.contains("--open-browser") { Browser.show() } // handy for testing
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
