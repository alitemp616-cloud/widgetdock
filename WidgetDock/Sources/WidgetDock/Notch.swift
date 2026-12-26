import AppKit
import SwiftUI

// Hover over the MacBook notch and it grows into a panel. While closed, it can widen a little to show what is going on.
// Own code; the idea is the same as apps like Boring Notch.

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

enum NotchTab: String, CaseIterable, Identifiable {
    case home, shelf, clipboard, timer, widgets
    var id: String { rawValue }
    var title: String { ["home": "Music and calendar", "shelf": "File shelf", "clipboard": "Clipboard history", "timer": "Timer", "widgets": "Widgets"][rawValue]! }
    var symbol: String { ["home": "house.fill", "shelf": "tray.full.fill", "clipboard": "doc.on.clipboard.fill", "timer": "timer", "widgets": "square.grid.2x2.fill"][rawValue]! }
}

/// A short message the closed notch shows by itself.
enum NotchHUD: Equatable { case volume(Double), brightness(Double), battery(String, Int), timerDone }

/// How wide the closed notch is: it grows for a message, else a running timer, else playing music.
func closedNotchWidth(_ notch: CGFloat, hud: Bool, timer: Bool, music: Bool) -> CGFloat { notch + (hud ? 196 : timer ? 128 : music ? 76 : 0) }

/// What to announce when the battery changes, if anything: plugging, unplugging, or falling to 20% or 10%.
func batteryAlert(was: (percent: Int, plugged: Bool), now: (percent: Int, plugged: Bool)) -> String? {
    if now.plugged != was.plugged { return now.plugged ? "Plugged in" : "Unplugged" }
    if !now.plugged, [20, 10].contains(where: { was.percent > $0 && now.percent <= $0 }) { return "Low battery" }
    return nil
}

@MainActor final class NotchState: ObservableObject {
    @Published var open = false
    @Published var tab = NotchTab.home
    @Published var hud: NotchHUD?
    var notch = CGSize.zero

    var closedWidth: CGFloat {
        closedNotchWidth(notch.width, hud: hud != nil, timer: NotchTimer.shared.active, music: NowPlayingModel.shared.track?.playing == true)
    }
}

struct NotchView: View {
    static let openSize = CGSize(width: 540, height: 152)
    @ObservedObject var state: NotchState
    @ObservedObject var music = NowPlayingModel.shared
    @ObservedObject var timer = NotchTimer.shared

    var body: some View {
        let open = state.open, radius: CGFloat = open ? 26 : 10
        let size = open ? Self.openSize : CGSize(width: state.closedWidth, height: state.notch.height)
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
        ZStack(alignment: .top) {
            if open { opened.transition(.opacity) } else { closed }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay(alignment: .top) {
            let shown = open && state.tab == .widgets
            NotchWidgets(shown: shown)
                .frame(width: Self.openSize.width - 28, height: Self.openSize.height - state.notch.height - 20)
                .padding(.top, state.notch.height + 8)
                .opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown)
        }
        .background(.black)
        .clipShape(shape)
        .contentShape(shape)
        .dropDestination(for: URL.self) { urls, _ in Shelf.shared.add(urls); state.tab = .shelf; return urls.contains(where: \.isFileURL) }
        .shadow(color: .black.opacity(open ? 0.4 : 0), radius: 8, y: 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark).fontDesign(.rounded).foregroundStyle(.white)
        .animation(.spring(response: 0.32, dampingFraction: 0.8), value: size)
    }

    private var opened: some View {
        VStack(spacing: 8) {
            // The top strip: tabs on the left of the camera, the time on the right.
            HStack(spacing: 0) {
                HStack(spacing: 2) {
                    ForEach(NotchTab.allCases) { tab in
                        Button { state.tab = tab } label: {
                            Image(systemName: tab.symbol).font(.system(size: 12)).frame(width: 30, height: 22)
                                .background(Capsule().fill(state.tab == tab ? Color.white.opacity(0.18) : .clear))
                                .foregroundStyle(state.tab == tab ? .white : .white.opacity(0.55)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(tab.title).accessibilityAddTraits(state.tab == tab ? .isSelected : []).help(tab.title)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: state.notch.width)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(ctx.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 12, weight: .semibold))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: state.notch.height)
            Group {
                switch state.tab {
                case .home: HStack(spacing: 14) { NowPlayingTile(size: .xl); CalendarColumn() }
                case .shelf: ShelfTab()
                case .clipboard: ClipboardTab()
                case .timer: TimerTab()
                case .widgets: Color.clear // drawn by the overlay below, which stays loaded
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 14).padding(.bottom, 12)
        .frame(width: Self.openSize.width, height: Self.openSize.height)
    }

    /// Two small wings beside the camera.
    private var closed: some View {
        let wing = max(0, (state.closedWidth - state.notch.width) / 2)
        return HStack(spacing: 0) {
            leftWing.frame(width: wing)
            Color.clear.frame(width: state.notch.width)
            rightWing.frame(width: wing)
        }
        .frame(height: state.notch.height)
    }

    @ViewBuilder private var leftWing: some View {
        if let hud = state.hud {
            switch hud {
            case .volume(let v): Image(systemName: v == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 13))
            case .brightness: Image(systemName: "sun.max.fill").font(.system(size: 13))
            case .battery(let text, _): Text(text).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            case .timerDone: Image(systemName: "bell.fill").font(.system(size: 13)).foregroundStyle(Theme.orange)
            }
        } else if music.track?.playing == true { artwork }
        else if timer.active { Image(systemName: "timer").font(.system(size: 13)).foregroundStyle(Theme.orange) }
    }

    @ViewBuilder private var rightWing: some View {
        if let hud = state.hud {
            switch hud {
            case .volume(let v), .brightness(let v):
                HStack(spacing: 6) {
                    Capsule().fill(.white.opacity(0.22)).frame(width: 48, height: 5)
                        .overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: 48 * min(1, max(0, v)), height: 5) }
                    Text("\(Int((v * 100).rounded()))").font(.system(size: 11, weight: .bold)).monospacedDigit().frame(width: 24, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(Int((v * 100).rounded())) percent")
            case .battery(_, let percent):
                Label("\(percent)%", systemImage: percent <= 20 ? "battery.25" : "battery.100").font(.system(size: 11, weight: .bold)).foregroundStyle(percent <= 20 ? Theme.coral : .white)
            case .timerDone: Text("Time's up").font(.system(size: 11, weight: .bold))
            }
        } else if timer.active {
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                Text(countdown(timer.remaining(at: ctx.date))).font(.system(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(Theme.orange)
            }
        } else if music.track?.playing == true { bars }
    }

    private var artwork: some View {
        Group {
            if let art = music.track?.art { Image(nsImage: art).resizable().scaledToFill() } else { Image(systemName: "music.note").font(.system(size: 12)) }
        }
        .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityLabel(music.track?.title ?? "Music playing")
    }

    /// Decorative: they move while something plays, they don't measure the sound.
    private var bars: some View {
        TimelineView(.periodic(from: .now, by: 0.22)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Theme.accent).frame(width: 3, height: 5 + 11 * abs(sin(t * (5 + Double(i)) + Double(i) * 1.7)))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: t)
        }
        .accessibilityHidden(true)
    }
}

/// AppKit otherwise keeps windows below the menu bar.
final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor final class NotchController {
    private var panel: NotchPanel?
    private var timer: Timer?
    private var enabled = false, history = false
    private let state = NotchState()
    private var notch = CGRect.zero, expanded = CGRect.zero
    private var ticks = 0, hudNumber = 0, dragNumber = NSPasteboard(name: .drag).changeCount
    private let volume = VolumeModel()
    private var lastVolume: (level: Double, muted: Bool)?, lastBrightness: Double?, lastBattery: (percent: Int, plugged: Bool)?

    /// Testing only: `--notch <tab>` holds the notch open on that tab; `--notch volume|battery|running` holds the closed notch on that message.
    private let pinned = CommandLine.arguments.firstIndex(of: "--notch").flatMap { CommandLine.arguments.dropFirst($0 + 1).first }

    init() {
        // Plugging in a display or closing the lid moves or removes the notch.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.apply(enabled: self.enabled, history: self.history) } }
        }
    }

    func apply(enabled: Bool, history: Bool) {
        let historyChanged = history != self.history || enabled != self.enabled
        self.enabled = enabled; self.history = history
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil); panel = nil; state.open = false; state.hud = nil
        let found = enabled ? NSScreen.screens.lazy.compactMap({ s in
            notchRect(screen: s.frame, top: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea?.width ?? 0, right: s.auxiliaryTopRightArea?.width ?? 0).map { (s.frame, $0) }
        }).first : nil
        // No notch, no history: there would be nowhere to see it. A screen change alone must not wipe what was already copied.
        if historyChanged || found == nil { Clipboard.shared.apply(enabled: found != nil && history) }
        guard let (screen, rect) = found else { return }
        notch = rect; state.notch = rect.size
        let size = NotchView.openSize
        expanded = CGRect(x: rect.midX - size.width / 2, y: screen.maxY - size.height, width: size.width, height: size.height)
        NowPlayingModel.shared.start()
        lastVolume = nil; lastBrightness = nil; lastBattery = nil

        // The window is always the open size (plus room for the shadow and spring) and ignores the mouse while closed, so the menu bar stays clickable.
        let p = NotchPanel(contentRect: CGRect(x: expanded.minX - 20, y: expanded.minY - 20, width: expanded.width + 40, height: expanded.height + 20),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = ClickThroughHost(rootView: NotchView(state: state))
        host.sizingOptions = []
        p.contentView = host
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1); p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.ignoresMouseEvents = true
        p.orderFrontRegardless()
        panel = p
        if let pinned {
            if let tab = NotchTab(rawValue: pinned) { state.tab = tab; state.open = true }
            if pinned == "browser" { Browser.show(notch: true) }
            if pinned == "volume" { state.hud = .volume(0.62) }
            if pinned == "battery" { state.hud = .battery("Plugged in", 84) }
            if pinned == "running" { NotchTimer.shared.start(minutes: 5) }
            fputs("notch window \(p.windowNumber)\n", stderr)
            return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
    }

    private func check() {
        ticks += 1
        if ticks % 3 == 0 { checkLevels() }
        if ticks % 25 == 1 { checkBattery() }
        if NotchTimer.shared.finish() { NSSound(named: "Glass")?.play(); show(.timerDone, seconds: 8) }

        // A file being dragged up to the notch opens the shelf. Any other drag passing by leaves the notch alone.
        let pressed = NSEvent.pressedMouseButtons != 0, drag = NSPasteboard(name: .drag)
        if !pressed { dragNumber = drag.changeCount }
        let draggingFile = pressed && drag.changeCount != dragNumber && drag.types?.contains(.fileURL) == true
        if !state.open && pressed && !draggingFile { return }
        if state.open && ItemEditor.isOpen { return } // the pointer is in the editor, which hangs below the notch

        let width = state.closedWidth
        let closed = CGRect(x: notch.midX - width / 2, y: notch.minY, width: width, height: notch.height)
        let open = notchShouldOpen(mouse: NSEvent.mouseLocation, notch: closed, expanded: expanded, open: state.open)
        if open && draggingFile && state.tab != .shelf { state.tab = .shelf }
        guard open != state.open else { return }
        state.open = open
        panel?.ignoresMouseEvents = !open
    }

    private func checkLevels() {
        volume.read()
        if volume.available {
            let now = (level: volume.level, muted: volume.muted)
            if let was = lastVolume, abs(was.level - now.level) > 0.005 || was.muted != now.muted { show(.volume(now.muted ? 0 : now.level), seconds: 1.5) }
            lastVolume = now
        }
        // A brightness key moves it by 1/16; the slow drift of automatic brightness stays under the threshold.
        if let now = DisplayBrightness.get() {
            if let was = lastBrightness, abs(was - now) > 0.03 { show(.brightness(now), seconds: 1.5) }
            lastBrightness = now
        }
    }

    private func checkBattery() {
        guard let b = Battery.read() else { return }
        let now = (percent: b.percent, plugged: b.plugged)
        if let was = lastBattery, let text = batteryAlert(was: was, now: now) { show(.battery(text, b.percent), seconds: 4) }
        lastBattery = now
    }

    private func show(_ hud: NotchHUD, seconds: Double) {
        hudNumber += 1
        let number = hudNumber
        state.hud = hud
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if let self, self.hudNumber == number { self.state.hud = nil }
        }
    }
}
