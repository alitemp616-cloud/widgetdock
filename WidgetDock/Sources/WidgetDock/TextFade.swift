import AppKit
import ApplicationServices

/// True when the bar hides what someone is typing: a single-line field (address bar, search box) under it, or the caret of a bigger text area near it.
func barCoversText(field: CGRect, caret: CGRect?, bar: CGRect) -> Bool {
    if field.height <= 60 || caret == nil { return field.intersects(bar) }
    return caret!.insetBy(dx: -40, dy: -40).intersects(bar)
}

/// Fades the bar to nearly transparent (and lets clicks through) while the focused text field, or the caret in it, is under the bar.
/// Reads the focused element through the Accessibility API, so it needs that permission; without it the bar simply never fades.
@MainActor final class TextFade {
    private weak var panel: NSPanel?
    private var timer: Timer?
    private var faded = false
    private var prodded = Set<pid_t>()
    static let fadedAlpha: CGFloat = 0.12

    init(panel: NSPanel) { self.panel = panel }

    func apply(enabled: Bool) {
        timer?.invalidate(); timer = nil
        guard enabled else { set(false); return }
        // Asks once (the system dialog) if the user hasn't allowed Accessibility yet.
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
    }

    private func set(_ on: Bool) {
        guard on != faded, let panel else { return }
        faded = on
        panel.ignoresMouseEvents = on
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; panel.animator().alphaValue = on ? Self.fadedAlpha : 1 }
    }

    private func check() {
        guard let panel, panel.isVisible, AXIsProcessTrusted() else { set(false); return }
        set(covered(panel.frame))
    }

    private func covered(_ bar: CGRect) -> Bool {
        // Ask the frontmost app: the system-wide "focused element" lookup often fails with cannotComplete.
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid() else { return false }
        let app = AXUIElementCreateApplication(pid)
        if prodded.insert(pid).inserted { // Chromium browsers only expose page fields once something asks for accessibility
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &ref) == .success, let ref else { return false }
        let el = ref as! AXUIElement
        func str(_ a: String) -> String? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(el, a as CFString, &v) == .success ? v as? String : nil }
        guard ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(str(kAXRoleAttribute) ?? "") else { return false }
        func rect(_ e: AXUIElement) -> CGRect? {
            var p: CFTypeRef?, s: CFTypeRef?, pt = CGPoint.zero, sz = CGSize.zero
            guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &s) == .success,
                  AXValueGetValue(p as! AXValue, .cgPoint, &pt), AXValueGetValue(s as! AXValue, .cgSize, &sz) else { return nil }
            return flip(CGRect(origin: pt, size: sz))
        }
        guard let field = rect(el) else { return false }
        var caret: CGRect?
        var range: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range {
            var b: CFTypeRef?
            var r = CGRect.zero
            if AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, range, &b) == .success,
               AXValueGetValue(b as! AXValue, .cgRect, &r), r.width + r.height > 0 { caret = flip(r) }
        }
        return barCoversText(field: field, caret: caret, bar: bar)
    }

    /// Accessibility uses a top-left origin on the main display; AppKit uses bottom-left.
    private func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - r.maxY, width: r.width, height: r.height)
    }
}
