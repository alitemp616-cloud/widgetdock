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
    case general = "General", appearance = "Appearance", apps = "Apps", shortcuts = "Shortcuts"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .general: "gearshape"; case .appearance: "paintbrush"; case .apps: "square.grid.2x2"; case .shortcuts: "command" }
    }
}

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @State private var pane = CommandLine.arguments.contains("--appearance") ? Pane.appearance : .general // test flag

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
                        case .apps: AppsPane()
                        case .shortcuts: ShortcutsPane()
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
        row("Weather city", hint: "Press Return to apply. The bar shows ? if the city can't be found.") {
            ThemedField(placeholder: "City", text: $city, symbol: "magnifyingglass") { settings.weatherCity = city.trimmingCharacters(in: .whitespaces) }.frame(width: 210)
        }
        row("Temperature") {
            Segmented(options: [(Units.auto, "Auto"), (.celsius, "°C"), (.fahrenheit, "°F")], selection: $settings.units)
        }
        row("Snap when dragging", hint: "The bar sticks to the horizontal middle and the bottom edge when you drag it close.") {
            ThemedToggle(label: "Snap when dragging", isOn: $settings.snap)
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
    let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
    var byID: [String: String] = [:]
    for dir in dirs {
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".app") {
            if let id = Bundle(path: dir + "/" + f)?.bundleIdentifier { byID[id] = String(f.dropLast(4)) }
        }
    }
    return byID.map { InstalledApp(id: $0.key, name: $0.value) }.sorted { $0.name.lowercased() < $1.name.lowercased() }
}

struct AppsPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var apps: [InstalledApp] = []
    @State private var query = ""

    private func name(_ id: String) -> String { apps.first { $0.id == id }?.name ?? id }
    private func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
    private var matches: [InstalledApp] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return apps.filter { !settings.pinnedApps.contains($0.id) && (q.isEmpty || $0.name.lowercased().contains(q)) }
    }

    var body: some View {
        Text("The Apps widget shows up to \(Settings.maxPins) pinned apps.").foregroundStyle(.secondary)
        VStack(spacing: 0) {
            ForEach(settings.pinnedApps, id: \.self) { id in
                HStack {
                    if let i = icon(id) { Image(nsImage: i).resizable().frame(width: 22, height: 22) }
                    Text(name(id))
                    Spacer()
                    IconButton(symbol: "chevron.up", label: "Move \(name(id)) up") { settings.movePin(id, by: -1) }
                    IconButton(symbol: "chevron.down", label: "Move \(name(id)) down") { settings.movePin(id, by: 1) }
                    IconButton(symbol: "xmark", label: "Unpin \(name(id))") { settings.unpin(id) }
                }
                .padding(8)
            }
        }
        .card()
        Text("Add an app").font(.system(size: 15, weight: .bold)).padding(.top, 6)
        ThemedField(placeholder: "Search apps", text: $query, symbol: "magnifyingglass")
        if settings.pinnedApps.count >= Settings.maxPins {
            Text("Unpin an app to add another.").font(.caption).foregroundStyle(.secondary)
        }
        LazyVStack(spacing: 0) {
            ForEach(matches.prefix(40)) { app in
                Button { settings.pin(app.id) } label: {
                    HStack {
                        if let i = icon(app.id) { Image(nsImage: i).resizable().frame(width: 20, height: 20) }
                        Text(app.name); Spacer(); Image(systemName: "pin")
                    }
                    .padding(8).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(settings.pinnedApps.count >= Settings.maxPins)
                .accessibilityLabel("Pin \(app.name)")
            }
        }
        .task { apps = await Task.detached { installedApps() }.value }
    }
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
