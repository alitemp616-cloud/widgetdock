import AppKit
import ApplicationServices

/// The auto-hiding macOS Dock and the bar must never overlap: true when the Dock's strip touches the bar.
func dockCollides(dock: CGRect, bar: CGRect) -> Bool { dock.intersects(bar) }

/// Slides the bar off the bottom of the screen while the macOS Dock is up, and back when the Dock hides again.
/// Reads the Dock's position through the Accessibility API (the window list doesn't change when it auto-shows), so it needs that permission.
/// Only acts when the Dock is set to auto-hide; a Dock that's always visible already has the bar sitting above it.
@MainActor final class DockSwap {
    private weak var panel: NSPanel?
    private var timer: Timer?
    private(set) var ducked = false
    /// True from the start of a slide until it ends: the app must not snap or save the bar's position meanwhile.
    private(set) var moving = false
    /// Where the bar lives while it's ducked away.
    private(set) var home = NSRect.zero

    init(panel: NSPanel) { self.panel = panel }

    func apply(enabled: Bool) {
        timer?.invalidate(); timer = nil
        guard enabled else { slide(to: false); return }
        Accessibility.askOnce()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
    }

    /// The bar was resized while ducked: keep `home` the right size, centred as before.
    func resizeHome(to size: CGSize) {
        home.origin.x -= (size.width - home.width) / 2
        home.size = size
    }

    private func check() {
        guard let panel, panel.isVisible, !moving, AXIsProcessTrusted(),
              UserDefaults(suiteName: "com.apple.dock")?.bool(forKey: "autohide") == true,
              let dock = dockFrame() else { return }
        slide(to: dockCollides(dock: dock, bar: ducked ? home : panel.frame))
    }

    private func slide(to duck: Bool) {
        guard let panel, duck != ducked else { return }
        let screen = (panel.screen ?? NSScreen.main ?? NSScreen.screens[0]).frame
        var f = panel.frame
        if duck { home = f; f.origin.y = screen.minY - f.height - 4 } else { f = home }
        ducked = duck; moving = true
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().setFrame(f, display: true) }, completionHandler: { [weak self] in
            Task { @MainActor in self?.moving = false }
        })
    }

    private var dockApp: AXUIElement?
    private func dockFrame() -> CGRect? {
        if dockApp == nil, let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier { dockApp = AXUIElementCreateApplication(pid) }
        guard let app = dockApp else { return nil }
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &kids) == .success else { dockApp = nil; return nil }
        for k in (kids as? [AXUIElement]) ?? [] {
            var role: CFTypeRef?, p: CFTypeRef?, s: CFTypeRef?, pt = CGPoint.zero, sz = CGSize.zero
            guard AXUIElementCopyAttributeValue(k, kAXRoleAttribute as CFString, &role) == .success, role as? String == "AXList",
                  AXUIElementCopyAttributeValue(k, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(k, kAXSizeAttribute as CFString, &s) == .success,
                  AXValueGetValue(p as! AXValue, .cgPoint, &pt), AXValueGetValue(s as! AXValue, .cgSize, &sz) else { continue }
            let h = NSScreen.screens.first?.frame.height ?? 0 // Accessibility y runs downward from the main display's top
            return CGRect(x: pt.x, y: h - (pt.y + sz.height), width: sz.width, height: sz.height)
        }
        return nil
    }
}

enum Accessibility {
    private static var asked = false
    /// Shows the system's Accessibility permission dialog, at most once per launch.
    static func askOnce() {
        guard !asked, !AXIsProcessTrusted() else { return }
        asked = true
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
}
