import AppKit
import ServiceManagement
import SwiftUI

enum Windows {
    private static var open: [String: NSWindow] = [:]
    @MainActor static func show<V: View>(_ key: String, title: String, size: NSSize, _ view: @autoclosure () -> V) {
        if open[key] == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = title
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .darkAqua); w.backgroundColor = NSColor(Theme.base)
            w.contentView = NSHostingView(rootView: view())
            w.isReleasedWhenClosed = false
            w.center()
            open[key] = w
        }
        NSApp.activate(ignoringOtherApps: true)
        open[key]?.makeKeyAndOrderFront(nil)
    }
}

enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSSound.beep() }
    }
}

extension Notification.Name { static let resetBarPosition = Notification.Name("resetBarPosition") }

/// Custom segmented control (no native pop-up or picker).
struct Segmented<T: Hashable>: View {
    let options: [(value: T, label: String)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].value == selection
                Button { selection = options[i].value } label: {
                    Text(options[i].label).font(.system(size: 12, weight: on ? .semibold : .regular)).padding(.horizontal, 12).padding(.vertical, 5)
                        .foregroundStyle(on ? .white : .secondary)
                        .background(Capsule().fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.clear)))
                        .shadow(color: on ? Theme.orange.opacity(0.35) : .clear, radius: 4)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(Capsule().fill(.black.opacity(0.28))).overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }
}

enum Pane: String, CaseIterable, Identifiable {
    case general = "General", appearance = "Appearance", shortcuts = "Shortcuts", profiles = "Profiles"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .general: "gearshape"; case .appearance: "paintbrush"; case .shortcuts: "command"; case .profiles: "square.stack" }
    }
}

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @State private var pane = UserDefaults.standard.string(forKey: "pane").flatMap(Pane.init) ?? .general // testing: -pane Profiles

    var body: some View {
        ZStack {
            ThemeBackground()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                        Text("WidgetDock").font(.system(size: 15, weight: .bold))
                    }
                    .padding(.bottom, 14).accessibilityElement(children: .combine)
                    ForEach(Pane.allCases) { p in SidebarButton(title: p.rawValue, symbol: p.symbol, on: pane == p) { pane = p } }
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.top, 44).padding(.bottom, 14).frame(width: 190)
                .background(Color.black.opacity(0.18))
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(pane.rawValue).font(.system(size: 26, weight: .heavy)).padding(.bottom, 4)
                        switch pane {
                        case .general: GeneralPane()
                        case .appearance: AppearancePane()
                        case .shortcuts: ShortcutsPane()
                        case .profiles: ProfilesPane()
                        }
                    }
                    .padding(.horizontal, 22).padding(.top, 40).padding(.bottom, 22).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(width: 680, height: 480)
        .fontDesign(.rounded).preferredColorScheme(.dark)
    }
}

/// One setting: a glass card with the title on the left and the control on the right.
func row<C: View>(_ title: String, hint: String? = nil, @ViewBuilder _ control: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        HStack { Text(title).font(.system(size: 13, weight: .medium)); Spacer(); control() }
        if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
    }
    .padding(14).card()
}

struct GeneralPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var login = LoginItem.enabled
    @State private var city = Settings.shared.weatherCity
    var body: some View {
        row("Launch at login") {
            ThemedToggle(label: "Launch at login", isOn: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.enabled }))
        }
        row("Default weather city", hint: "Used by new Weather widgets. Right-click a widget on the bar to set its own city, source and apps.") {
            ThemedField(placeholder: "City", text: $city, symbol: "magnifyingglass") { settings.weatherCity = city.trimmingCharacters(in: .whitespaces) }.frame(width: 210)
        }
        row("Temperature") {
            Segmented(options: [(Units.auto, "Auto"), (.celsius, "°C"), (.fahrenheit, "°F")], selection: $settings.units)
        }
        row("Snap when dragging", hint: "The bar sticks to the horizontal middle and the bottom edge when you drag it close.") {
            ThemedToggle(label: "Snap when dragging", isOn: $settings.snap)
        }
        row("Notch", hint: "Move the pointer to the notch to open it: music and calendar, file shelf, clipboard history, timer and its own widgets (add them in Widgets, under Notch). Only on screens with a notch.") {
            ThemedToggle(label: "Notch", isOn: $settings.notch)
        }
        row("Clipboard history", hint: "The notch remembers your last 20 copies, in memory only. Passwords marked private are never kept. Turning this off forgets them.") {
            ThemedToggle(label: "Clipboard history", isOn: $settings.clipboardHistory)
        }
        row("Swap with the Dock", hint: "When your Dock is set to hide, the bar slides down while the Dock is showing and comes back when it hides. Needs Accessibility permission, like the fade below.") {
            ThemedToggle(label: "Swap with the Dock", isOn: $settings.avoidDock)
        }
        row("Fade over text fields", hint: "The bar turns almost transparent when it covers an address bar, search box or the text you're typing, so you can see it. Needs Accessibility permission (System Settings > Privacy & Security).") {
            ThemedToggle(label: "Fade over text fields", isOn: $settings.fadeOverText)
        }
        row("Bar position") {
            GlowButton(title: "Reset Position", symbol: "arrow.counterclockwise") { NotificationCenter.default.post(name: .resetBarPosition, object: nil) }
        }
    }
}

/// One selectable preset: a small preview of the plate and its tint, with the name underneath.
struct PresetCard: View {
    let preset: Preset
    @Binding var selection: Preset
    var body: some View {
        let on = preset == selection
        Button { selection = preset } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(preset.frosted ? Color(white: 0.12) : Color(white: 0.09))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: preset.tint.map { $0.opacity(0.55 * preset.strength) }, startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .overlay(HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white.opacity(0.18 * preset.gloss + 0.04)) }
                    }.padding(7))
                    .frame(width: 68, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.15)), lineWidth: on ? 2.5 : 1))
                Text(preset.name).font(.system(size: 11, weight: on ? .semibold : .regular)).foregroundStyle(on ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.name) style").accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct AppearancePane: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        row("Size  \(Int(settings.scale * 100))%") { ThemedSlider(label: "Size", value: $settings.scale, range: 0.7...1.4).frame(width: 220) }
        row("Spacing  \(Int(settings.spacing)) pt") { ThemedSlider(label: "Spacing", value: $settings.spacing, range: 2...14, step: 1).frame(width: 220) }
        VStack(alignment: .leading, spacing: 8) {
            Text("Style").font(.system(size: 13, weight: .medium))
            HStack(spacing: 8) { ForEach(Preset.allCases) { PresetCard(preset: $0, selection: $settings.preset) } }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
        row("Light or dark") { Segmented(options: [(Tone.auto, "Auto"), (.dark, "Dark"), (.light, "Light")], selection: $settings.tone) }
        row("Widget colors") { Segmented(options: [(false, "Colorful"), (true, "Monochrome")], selection: $settings.monochrome) }
        row("Tile backgrounds") { ThemedToggle(label: "Tile backgrounds", isOn: $settings.tileBackgrounds) }
        GlowButton(title: "Reset Appearance", symbol: "arrow.counterclockwise") { settings.resetAppearance() }
    }
}

struct InstalledApp: Identifiable { let id: String; let name: String }

func installedApps() -> [InstalledApp] {
    // Apps can sit in subfolders (/Applications/downloaded/Claude.app) and Finder lives in CoreServices, so look three folders deep, plus whatever is running.
    let dirs = ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"]
    var byID: [String: String] = [:]
    func add(_ url: URL) { if let id = Bundle(url: url.resolvingSymlinksInPath())?.bundleIdentifier { byID[id] = url.deletingPathExtension().lastPathComponent } }
    // contentsOfDirectory (unlike an enumerator) lists symlinks such as Safari.app.
    func scan(_ dir: String, depth: Int) {
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where !f.hasPrefix(".") {
            let path = dir + "/" + f
            if f.hasSuffix(".app") { add(URL(fileURLWithPath: path)) } else if depth > 0 { scan(path, depth: depth - 1) }
        }
    }
    for dir in dirs { scan(dir, depth: 2) }
    add(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { if let u = app.bundleURL { add(u) } }
    return byID.map { InstalledApp(id: $0.key, name: $0.value) }.sorted { $0.name.lowercased() < $1.name.lowercased() }
}

struct ShortcutsPane: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        row("Hide / show the bar", hint: "⌃⌥⌘D. The bar always starts visible after a relaunch.") {
            ThemedToggle(label: "Hide or show the bar", isOn: $settings.hideShortcut)
        }
        row("Switch profile", hint: "⌃⌥⌘1 to ⌃⌥⌘8 pick the first to eighth profile.") {
            ThemedToggle(label: "Switch profile shortcuts", isOn: $settings.profileShortcuts)
        }
        Text("Shortcuts are fixed for now. If another app already uses one, turn that one off here.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct ProfilesPane: View {
    @ObservedObject var store = Store.shared
    var body: some View {
        Text("A profile is a separate set of dock widgets. With more than one, tabs appear above the dock. The notch stays the same in every profile.")
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        ForEach(store.profiles) { p in
            let on = p.id == store.activeID
            HStack(spacing: 10) {
                Button { store.activeID = p.id } label: {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                        .foregroundStyle(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Use \(p.name)").accessibilityAddTraits(on ? .isSelected : [])
                ThemedField(placeholder: "Name", text: Binding(get: { p.name }, set: { store.rename(p.id, $0) }))
                IconButton(symbol: "trash", label: "Delete \(p.name)") { store.delete(p.id) }.disabled(store.profiles.count < 2)
            }
            .padding(10).card()
        }
        GlowButton(title: "New Profile", symbol: "plus") { store.newProfile() }.disabled(store.profiles.count >= Store.maxProfiles)
    }
}
