import AppKit
import SwiftUI

// Right-click (or control-click) a widget on the bar to edit it. The editor is a custom popover, not a native menu.

struct RightClickCatcher: NSViewRepresentable {
    let action: (NSView) -> Void
    func makeNSView(context: Context) -> NSView { let v = CatcherView(); v.action = action; return v }
    func updateNSView(_ v: NSView, context: Context) { (v as? CatcherView)?.action = action }

    /// Invisible to everything except right-clicks, so normal clicks still reach the widget underneath.
    final class CatcherView: NSView {
        var action: ((NSView) -> Void)?
        private var wantsEvent: Bool {
            guard let e = NSApp.currentEvent else { return false }
            return e.type == .rightMouseDown || (e.type == .leftMouseDown && e.modifierFlags.contains(.control))
        }
        override func hitTest(_ p: NSPoint) -> NSView? { wantsEvent ? super.hitTest(p) : nil }
        override func rightMouseDown(with e: NSEvent) { action?(self) }
        override func mouseDown(with e: NSEvent) { action?(self) }
    }
}

extension View {
    func editable(_ id: UUID) -> some View { overlay(RightClickCatcher { ItemEditor.show(id, from: $0) }) }
}

@MainActor enum ItemEditor {
    private static var popover: NSPopover?
    static var isOpen: Bool { popover?.isShown == true }
    static func show(_ id: UUID, from view: NSView) {
        popover?.close()
        let p = NSPopover(); p.behavior = .transient
        let host = NSHostingController(rootView: ItemEditorView(id: id) { p.close() })
        host.sizingOptions = [.preferredContentSize]
        p.contentViewController = host
        popover = p
        NSApp.activate(ignoringOtherApps: true)
        p.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
        host.view.window?.makeKey()
    }
}

struct ItemEditorView: View {
    let id: UUID
    let close: () -> Void
    @ObservedObject var store = Store.shared

    var body: some View {
        Group {
            if let item = store.item(id) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Edit \(item.kind.title)", systemImage: item.kind.symbol).font(.system(size: 16, weight: .heavy))
                    if item.kind.sizes.count > 1 {
                        EditorSection(title: "Size", hint: "S is a square block; larger sizes are wider and show more.") {
                            Segmented(options: item.kind.sizes.map { ($0, $0.label) }, selection: Binding(get: { item.size }, set: { Store.shared.setConfig(id, "size", $0.rawValue) }))
                        }
                    }
                    switch item.kind {
                    case .apps: AppsEditor(id: id)
                    case .stats, .cpu, .memory, .battery: StatsEditor(id: id)
                    case .weather: WeatherEditor(id: id)
                    case .monthDots: HabitEditor(id: id)
                    case .claude: ClaudeEditor(id: id)
                    case .clock, .nowPlaying, .dayProgress, .volume, .brightness: EmptyView()
                    }
                    HStack {
                        GlowButton(title: store.isInNotch(id) ? "Remove from notch" : "Remove from bar", symbol: "trash", destructive: true) { store.remove(id); close() }
                        Spacer()
                        GlowButton(title: "Done", prominent: true) { close() }
                    }
                }
            } else {
                Text("This widget is gone.").padding()
            }
        }
        .padding(16).frame(width: 330)
        .background(ThemeBackground())
        .fontDesign(.rounded).preferredColorScheme(.dark)
    }
}

private func binding(_ id: UUID, _ key: String, _ def: String = "") -> Binding<String> {
    Binding(get: { Store.shared.item(id)?.config[key] ?? def }, set: { Store.shared.setConfig(id, key, $0) })
}

private struct EditorSection<C: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder let content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            content
            if let hint { Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: Apps

/// Choose between 1 and `max` apps. Used by the Apps widget editor.
struct AppPicker: View {
    @Binding var selected: [String]
    let max: Int
    @State private var apps: [InstalledApp] = []
    @State private var query = ""

    private func name(_ id: String) -> String {
        apps.first { $0.id == id }?.name
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id
    }
    private func icon(_ id: String) -> NSImage? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) } }
    private var matches: [InstalledApp] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return apps.filter { !selected.contains($0.id) && (q.isEmpty || $0.name.lowercased().contains(q)) }
    }
    private func move(_ id: String, _ d: Int) {
        guard let i = selected.firstIndex(of: id), selected.indices.contains(i + d) else { return }
        selected.swapAt(i, i + d)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                ForEach(selected, id: \.self) { id in
                    HStack(spacing: 6) {
                        if let i = icon(id) { Image(nsImage: i).resizable().frame(width: 22, height: 22) }
                        Text(name(id)).lineLimit(1)
                        Spacer()
                        IconButton(symbol: "chevron.up", label: "Move \(name(id)) up") { move(id, -1) }
                        IconButton(symbol: "chevron.down", label: "Move \(name(id)) down") { move(id, 1) }
                        IconButton(symbol: "xmark", label: "Remove \(name(id))") { selected.removeAll { $0 == id } }.disabled(selected.count <= 1)
                    }
                    .padding(8)
                }
            }
            .card(radius: 12)
            Text(selected.count >= max ? "Remove an app to add another." : "Add an app (\(selected.count) of \(max))").font(.caption).foregroundStyle(.secondary)
            ThemedField(placeholder: "Search apps", text: $query, symbol: "magnifyingglass")
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(matches.prefix(300)) { app in
                        Button { if selected.count < max { selected.append(app.id) } } label: {
                            HStack {
                                if let i = icon(app.id) { Image(nsImage: i).resizable().frame(width: 20, height: 20) }
                                Text(app.name); Spacer(); Image(systemName: "plus.circle")
                            }
                            .padding(6).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(selected.count >= max).accessibilityLabel("Add \(app.name)")
                    }
                }
            }
            .frame(height: 120)
        }
        .task { apps = await Task.detached { installedApps() }.value }
    }
}

struct AppsEditor: View {
    let id: UUID
    @ObservedObject var settings = Settings.shared
    var body: some View {
        EditorSection(title: "Apps on the dock", hint: "Pick 1 to 4. One shows big, two side by side, three or four as a grid.") {
            AppPicker(selected: Binding(
                get: { Store.shared.item(id).map { $0.config["apps"] != nil ? $0.list("apps") : settings.pinnedApps } ?? [] },
                set: { Store.shared.setConfig(id, "apps", $0.joined(separator: ",")) }), max: Settings.maxPins)
        }
    }
}

// MARK: Stats

struct StatsEditor: View {
    let id: UUID
    @ObservedObject var store = Store.shared
    private var chosen: Set<String> { Set(store.item(id)?.list("metrics") ?? []) }
    private func set(_ m: Metric, _ on: Bool) {
        var s = chosen
        if on { s.insert(m.rawValue) } else if s.count > 1 { s.remove(m.rawValue) } // keep at least one
        store.setConfig(id, "metrics", Metric.allCases.map(\.rawValue).filter(s.contains).joined(separator: ","))
    }
    var body: some View {
        EditorSection(title: "Show", hint: "Each one becomes a ring in the same widget. Wi-Fi shows signal strength; the network name needs Location permission, so it isn't shown.") {
            VStack(spacing: 0) {
                ForEach(Metric.allCases.filter(\.available)) { m in
                    HStack {
                        Image(systemName: m.symbol).frame(width: 22)
                        Text(m.title)
                        Spacer()
                        ThemedToggle(label: m.title, isOn: Binding(get: { chosen.contains(m.rawValue) }, set: { set(m, $0) }))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                }
            }
            .card(radius: 12)
        }
    }
}

// MARK: Weather

struct WeatherEditor: View {
    let id: UUID
    @State private var city = ""
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorSection(title: "Location", hint: "Press Return to apply. The widget shows ? if the place can't be found.") {
                ThemedField(placeholder: "City", text: $city, symbol: "mappin.and.ellipse") {
                    Store.shared.setConfig(id, "city", city.trimmingCharacters(in: .whitespaces))
                }
            }
            EditorSection(title: "Weather from", hint: "Both are free and need no account. Open-Meteo is for non-commercial use; wttr.in is community-run and can be slow.") {
                Segmented(options: WeatherSource.allCases.map { ($0.rawValue, $0.name) }, selection: binding(id, "source", WeatherSource.openMeteo.rawValue))
            }
        }
        .onAppear { city = Store.shared.item(id)?.config["city"] ?? settings.weatherCity }
    }
}

// MARK: Habit tracker

struct HabitEditor: View {
    let id: UUID
    @State private var url = ""
    @State private var key = ""
    private var invalid: Bool { !url.isEmpty && HabitModel.allowed(url) == nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorSection(title: "Habit") { ThemedField(placeholder: "e.g. Gym, Read, Code", text: binding(id, "name")) }
            EditorSection(title: "Habit Journal site", hint: invalid ? "Needs an https:// address." : "Press Return to apply. Leave it as is to use the Habit Journal site.") {
                ThemedField(placeholder: HabitModel.defaultSite, text: $url, symbol: "link") {
                    let t = url.trimmingCharacters(in: .whitespaces)
                    Store.shared.setConfig(id, "url", t == HabitModel.defaultSite ? "" : t)
                }
            }
            EditorSection(title: "Your API key",
                    hint: "On the site, open Account > API keys, create a key that is Read only, and paste it here. Press Return. It stays in your Mac's Keychain, and days where you met your daily goal show up here. Ticks you make here are not sent back. Clear the box to stop syncing.") {
                ThemedField(placeholder: "hj_…", text: $key, symbol: "key", secure: true) {
                    let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
                    Keychain.set(id.uuidString, k)
                    Store.shared.setConfig(id, "sync", k.isEmpty ? "" : String(Int(Date().timeIntervalSince1970)))
                }
            }
        }
        .onAppear {
            let u = Store.shared.item(id)?.config["url"] ?? ""
            url = u.isEmpty ? HabitModel.defaultSite : u
            key = Keychain.get(id.uuidString) ?? ""
        }
    }
}

// MARK: Claude usage

struct ClaudeEditor: View {
    let id: UUID
    @ObservedObject var usage = ClaudeUsage.shared
    @State private var five = ""
    @State private var week = ""
    private func millions(_ t: Int) -> String { String(format: "%.1f", Double(t) / 1_000_000) }
    private func apply(_ key: String, _ text: String) {
        if let v = Double(text.trimmingCharacters(in: .whitespaces)), v > 0 { Store.shared.setConfig(id, key, String(v)) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let l = usage.live {
                Text("Live from your Claude account: \(Int(l.five * 100))% of the 5-hour limit\(l.week.map { ", \(Int($0 * 100))% of the week" } ?? ""). Nothing to set up.")
                    .font(.system(size: 12, weight: .medium))
                Text("It uses the login Claude Code keeps in your Keychain, and only asks Anthropic. The limits below are used only if that isn't available.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            } else {
                Text("Estimating from this Mac's Claude Code logs. \(usage.liveNote)").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Text("This Mac's logs: \(millions(usage.numbers.sessionTokens))M tokens this session, \(millions(usage.numbers.weekTokens))M this week.")
                .font(.system(size: 12, weight: .medium))
            EditorSection(title: "Fallback 5-hour limit (millions of tokens)") {
                HStack {
                    ThemedField(placeholder: "5", text: $five) { apply("limit5", five) }
                    GlowButton(title: "Use now") { five = millions(usage.numbers.sessionTokens); apply("limit5", five) }
                }
            }
            EditorSection(title: "Fallback weekly limit (millions of tokens)",
                    hint: "Anthropic doesn't publish your plan's exact limits. This counts Claude Code tokens on this Mac (input, output, cache writes) and compares them with the limits you set. When Claude tells you you've hit a limit, tap Use now to calibrate. Claude.ai chats and other devices aren't included.") {
                HStack {
                    ThemedField(placeholder: "40", text: $week) { apply("limitWeek", week) }
                    GlowButton(title: "Use now") { week = millions(usage.numbers.weekTokens); apply("limitWeek", week) }
                }
            }
        }
        .onAppear {
            usage.start()
            let it = Store.shared.item(id)
            five = it?.config["limit5"] ?? "5"; week = it?.config["limitWeek"] ?? "40"
        }
    }
}
