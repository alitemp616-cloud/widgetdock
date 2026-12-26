import AppKit
import SwiftUI

// Hover over the MacBook notch and it grows into a panel. Own code; the idea is the same as apps like Boring Notch.

/// The hardware notch in screen coordinates (bottom-left origin), or nil on a screen without one.
func notchRect(screen: CGRect, top: CGFloat, left: CGFloat, right: CGFloat) -> CGRect? {
    let width = screen.width - left - right
    guard top > 0, left > 0, right > 0, width > 0 else { return nil }
    return CGRect(x: screen.minX + left, y: screen.maxY - top, width: width, height: top)
}

/// Touching the notch opens it; it then stays open while the pointer is anywhere over the expanded panel. Edges count: the pointer stops on the top row.
func notchShouldOpen(mouse: CGPoint, notch: CGRect, expanded: CGRect, open: Bool) -> Bool {
    let r = open ? expanded : notch
    return mouse.x >= r.minX && mouse.x <= r.maxX && mouse.y >= r.minY && mouse.y <= r.maxY
}

@MainActor final class NotchState: ObservableObject {
    @Published var open = false
    var notch = CGSize.zero
}

struct NotchView: View {
    static let openSize = CGSize(width: 400, height: 108)
    @ObservedObject var state: NotchState
    var body: some View {
        let open = state.open, radius: CGFloat = open ? 26 : 10
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
        // The content stays alive while closed, so it is already loaded when the notch opens.
        NowPlayingTile(size: .xl)
            .padding(.top, state.notch.height + 8)
            .opacity(open ? 1 : 0)
            .frame(width: open ? Self.openSize.width : state.notch.width, height: open ? Self.openSize.height : state.notch.height, alignment: .top)
            .background(.black)
            .clipShape(shape)
            .shadow(color: .black.opacity(open ? 0.4 : 0), radius: 8, y: 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark).fontDesign(.rounded)
            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: open)
    }
}

/// AppKit otherwise keeps windows below the menu bar.
final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor final class NotchController {
    private var panel: NotchPanel?
    private var timer: Timer?
    private var enabled = false
    private let state = NotchState()
    private var notch = CGRect.zero, expanded = CGRect.zero

    init() {
        // Plugging in a display or closing the lid moves or removes the notch.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.apply(enabled: self.enabled) } }
        }
    }

    func apply(enabled: Bool) {
        self.enabled = enabled
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil); panel = nil; state.open = false
        guard enabled, let found = NSScreen.screens.lazy.compactMap({ s in
            notchRect(screen: s.frame, top: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea?.width ?? 0, right: s.auxiliaryTopRightArea?.width ?? 0).map { (s.frame, $0) }
        }).first else { return }
        let (screen, rect) = found
        notch = rect; state.notch = rect.size
        let size = NotchView.openSize
        expanded = CGRect(x: rect.midX - size.width / 2, y: screen.maxY - size.height, width: size.width, height: size.height)

        // The window is always the open size (plus room for the shadow and spring) and ignores the mouse while closed, so the menu bar stays clickable.
        let p = NotchPanel(contentRect: expanded.insetBy(dx: -20, dy: 0).offsetBy(dx: 0, dy: -20).union(expanded), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = ClickThroughHost(rootView: NotchView(state: state))
        host.sizingOptions = []
        p.contentView = host
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1); p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.ignoresMouseEvents = true
        p.orderFrontRegardless()
        panel = p
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
    }

    private func check() {
        if !state.open && NSEvent.pressedMouseButtons != 0 { return } // don't pop open while dragging something past the notch
        let open = notchShouldOpen(mouse: NSEvent.mouseLocation, notch: notch, expanded: expanded, open: state.open)
        guard open != state.open else { return }
        state.open = open
        panel?.ignoresMouseEvents = !open
    }
}
