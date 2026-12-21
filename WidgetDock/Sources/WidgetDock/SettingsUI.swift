import AppKit
import ServiceManagement
import SwiftUI

enum Windows {
    private static var open: [String: NSWindow] = [:]
    @MainActor static func show<V: View>(_ key: String, title: String, size: NSSize, _ view: @autoclosure () -> V) {
        if open[key] == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = title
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
                    Text(options[i].label).font(.system(size: 12)).padding(.horizontal, 12).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.white.opacity(0.2) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.08)))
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
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Pane.allCases) { p in
                    Button { pane = p } label: {
                        Label(p.rawValue, systemImage: p.symbol).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8).contentShape(Rectangle())
                            .background(RoundedRectangle(cornerRadius: 8).fill(pane == p ? Color.white.opacity(0.14) : .clear))
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(pane == p ? .isSelected : [])
                }
                Spacer()
            }
            .padding(14).frame(width: 170)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(pane.rawValue).font(.title3.bold())
                    switch pane {
                    case .general: GeneralPane()
                    case .appearance: AppearancePane()
                    case .apps: AppsPane()
                    case .shortcuts: ShortcutsPane()
                    }
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 680, height: 480)
        .preferredColorScheme(.dark)
    }
}

private func row<C: View>(_ title: String, hint: String? = nil, @ViewBuilder _ control: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        HStack { Text(title); Spacer(); control() }
        if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
    }
}

struct GeneralPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var login = LoginItem.enabled
    @State private var city = Settings.shared.weatherCity
    var body: some View {
        row("Launch at login") {
            Toggle("Launch at login", isOn: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.enabled })).labelsHidden()
        }
        row("Weather city", hint: "Press Return to apply. The bar shows ? if the city can't be found.") {
            TextField("City", text: $city).frame(width: 200).onSubmit { settings.weatherCity = city.trimmingCharacters(in: .whitespaces) }
        }
        row("Temperature") {
            Segmented(options: [(Units.auto, "Auto"), (.celsius, "°C"), (.fahrenheit, "°F")], selection: $settings.units)
        }
        row("Snap when dragging", hint: "The bar sticks to the horizontal middle and the bottom edge when you drag it close.") {
            Toggle("Snap when dragging", isOn: $settings.snap).labelsHidden()
        }
        row("Bar position") {
            Button("Reset Position") { NotificationCenter.default.post(name: .resetBarPosition, object: nil) }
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
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Color.accentColor : .white.opacity(0.15), lineWidth: on ? 2 : 1))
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
        row("Size  \(Int(settings.scale * 100))%") { Slider(value: $settings.scale, in: 0.7...1.4).frame(width: 220) }
        row("Spacing  \(Int(settings.spacing)) pt") { Slider(value: $settings.spacing, in: 2...14, step: 1).frame(width: 220) }
        VStack(alignment: .leading, spacing: 6) {
            Text("Style")
            HStack(spacing: 8) { ForEach(Preset.allCases) { PresetCard(preset: $0, selection: $settings.preset) } }
        }
        row("Light or dark") { Segmented(options: [(Tone.auto, "Auto"), (.dark, "Dark"), (.light, "Light")], selection: $settings.tone) }
        row("Widget colors") { Segmented(options: [(false, "Colorful"), (true, "Monochrome")], selection: $settings.monochrome) }
        row("Tile backgrounds") { Toggle("Tile backgrounds", isOn: $settings.tileBackgrounds).labelsHidden() }
        Button("Reset Appearance") { settings.resetAppearance() }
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
                    button("chevron.up", "Move \(name(id)) up") { settings.movePin(id, by: -1) }
                    button("chevron.down", "Move \(name(id)) down") { settings.movePin(id, by: 1) }
                    button("xmark.circle.fill", "Unpin \(name(id))") { settings.unpin(id) }
                }
                .padding(8)
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
        Text("Add an app").font(.headline)
        TextField("Search apps", text: $query)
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
                    .padding(6).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(settings.pinnedApps.count >= Settings.maxPins)
                .accessibilityLabel("Pin \(app.name)")
            }
        }
        .task { apps = await Task.detached { installedApps() }.value }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(.borderless).accessibilityLabel(label)
    }
}

struct ShortcutsPane: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        row("Hide / show the bar", hint: "⌃⌥⌘D. The bar always starts visible after a relaunch.") {
            Toggle("Hide or show the bar", isOn: $settings.hideShortcut).labelsHidden()
        }
        row("Switch profile", hint: "⌃⌥⌘1 to ⌃⌥⌘8 pick the first to eighth profile.") {
            Toggle("Switch profile shortcuts", isOn: $settings.profileShortcuts).labelsHidden()
        }
        Text("Shortcuts are fixed for now. If another app already uses one, turn that one off here.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
