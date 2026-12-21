import AppKit
import SwiftUI

/// Look of the app's own windows: deep aubergine with soft orange, violet and teal glows, glass cards,
/// and one warm orange-to-coral accent. Every control here is custom (no native pop-ups, switches or sliders).
enum Theme {
    static let orange = Color(red: 1.0, green: 0.55, blue: 0.22)
    static let coral = Color(red: 1.0, green: 0.30, blue: 0.42)
    static let base = Color(red: 0.075, green: 0.06, blue: 0.11)
    static let accent = LinearGradient(colors: [orange, coral], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ThemeBackground: View {
    var body: some View {
        ZStack {
            Theme.base
            Circle().fill(Theme.orange.opacity(0.30)).frame(width: 420).blur(radius: 90).offset(x: -260, y: -190)
            Circle().fill(Color.purple.opacity(0.30)).frame(width: 380).blur(radius: 100).offset(x: 280, y: -120)
            Circle().fill(Color.teal.opacity(0.24)).frame(width: 420).blur(radius: 110).offset(x: 60, y: 280)
        }
        .clipped().ignoresSafeArea()
    }
}

extension View {
    /// Glass card: faint white gradient with a bright top edge.
    func card(radius: CGFloat = 16) -> some View {
        let s = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(s.fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
            .overlay(s.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// Pill switch.
struct ThemedToggle: View {
    let label: String
    @Binding var isOn: Bool
    var body: some View {
        Button { withAnimation(.spring(duration: 0.2)) { isOn.toggle() } } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 2, y: 1).padding(3)
            }
            .frame(width: 46, height: 28)
            .shadow(color: isOn ? Theme.orange.opacity(0.45) : .clear, radius: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label).accessibilityValue(isOn ? "on" : "off").accessibilityAddTraits(.isToggle)
    }
}

/// Slider with a gradient track. Drag it, use the arrow keys when focused, or VoiceOver's adjust gesture.
struct ThemedSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    var focusRing = true
    @FocusState private var focused: Bool

    private var span: Double { range.upperBound - range.lowerBound }
    private func set(_ v: Double) {
        var c = min(range.upperBound, max(range.lowerBound, v))
        if let step { c = range.lowerBound + ((c - range.lowerBound) / step).rounded() * step }
        value = c
    }
    private func nudge(_ dir: Int) { set(value + Double(dir) * (step ?? span / 20)) }

    var body: some View {
        GeometryReader { g in
            let f = (value - range.lowerBound) / span
            let x = (g.size.width - 22) * f
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12)).frame(height: 8)
                Capsule().fill(Theme.accent).frame(width: x + 11, height: 8)
                Circle().fill(.white).frame(width: 22, height: 22).shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .overlay(Circle().strokeBorder(Theme.orange, lineWidth: focused && focusRing ? 2.5 : 0))
                    .offset(x: x)
            }
            .frame(height: 22).contentShape(Rectangle())
            .overlay(PointerDrag { x, w in set(range.lowerBound + min(1, max(0, (x - 11) / (w - 22))) * span) })
        }
        .frame(height: 22)
        .focusable().focused($focused).focusEffectDisabled()
        .onMoveCommand { d in if d == .left || d == .down { nudge(-1) } else if d == .right || d == .up { nudge(1) } }
        .accessibilityElement().accessibilityLabel(label)
        .accessibilityValue("\(Int(((value - range.lowerBound) / span * 100).rounded())) percent")
        .accessibilityAdjustableAction { d in nudge(d == .increment ? 1 : -1) }
    }
}

/// Text box: glass capsule that glows when focused.
struct ThemedField: View {
    let placeholder: String
    @Binding var text: String
    var symbol: String?
    var secure = false
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
            Group { if secure { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) } }
                .textFieldStyle(.plain).focused($focused).focusEffectDisabled().tint(Theme.orange).onSubmit(onSubmit)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(.black.opacity(0.28)))
        .overlay(Capsule().strokeBorder(focused ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.16)), lineWidth: focused ? 1.5 : 1))
        .shadow(color: focused ? Theme.orange.opacity(0.35) : .clear, radius: 6)
        .contentShape(Capsule()).onTapGesture { focused = true }
    }
}

struct GlowButton: View {
    let title: String
    var symbol: String?
    var prominent = false
    var destructive = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) { if let symbol { Image(systemName: symbol) }; Text(title) }
                .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 8)
                .foregroundStyle(destructive ? Color(red: 1, green: 0.5, blue: 0.55) : .white)
                .background(Capsule().fill(prominent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.10))))
                .overlay(Capsule().strokeBorder(.white.opacity(prominent ? 0.35 : 0.18), lineWidth: 1))
                .shadow(color: prominent ? Theme.orange.opacity(0.4) : .clear, radius: 6)
                .opacity(enabled ? 1 : 0.4).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Small round icon button (move up/down, remove).
struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                .background(Circle().fill(.white.opacity(0.10))).overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
                .opacity(enabled ? 1 : 0.4).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Sidebar entry: icon and name, with the accent gradient behind the selected one.
struct SidebarButton: View {
    let title: String
    let symbol: String?
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).frame(width: 20) }
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13, weight: on ? .semibold : .regular))
            .padding(.horizontal, 10).padding(.vertical, 9).contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.clear)))
            .shadow(color: on ? Theme.orange.opacity(0.35) : .clear, radius: 6)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Reports the pointer's x position while pressed or dragged. Unlike a SwiftUI drag gesture it stops the bar's window from being dragged along.
struct PointerDrag: NSViewRepresentable {
    let onChange: (CGFloat, CGFloat) -> Void
    func makeNSView(context: Context) -> V { let v = V(); v.onChange = onChange; return v }
    func updateNSView(_ v: V, context: Context) { v.onChange = onChange }
    final class V: NSView {
        var onChange: ((CGFloat, CGFloat) -> Void)?
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with e: NSEvent) { report(e) }
        override func mouseDragged(with e: NSEvent) { report(e) }
        private func report(_ e: NSEvent) { onChange?(convert(e.locationInWindow, from: nil).x, bounds.width) }
    }
}
