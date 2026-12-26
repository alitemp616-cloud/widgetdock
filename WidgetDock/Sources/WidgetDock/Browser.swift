import AppKit
import ServiceManagement
import SwiftUI

/// Widget browser + profile manager window.
enum Browser {
    @MainActor static func show(notch: Bool = false) { Store.shared.editingNotch = notch; Windows.show("browser", title: "WidgetDock: Widgets & Profiles", size: NSSize(width: 760, height: 540), BrowserView()) }
}

struct BrowserView: View {
    @ObservedObject var store = Store.shared
    @State private var query = ""

    var body: some View {
        ZStack {
            ThemeBackground()
            HStack(spacing: 0) {
                sidebar.frame(width: 210).background(Color.black.opacity(0.18))
                main
            }
        }
        .frame(width: 760, height: 540)
        .fontDesign(.rounded).preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Profiles").font(.system(size: 22, weight: .heavy)).padding(.bottom, 6)
            ForEach(store.profiles) { p in
                SidebarButton(title: p.name, symbol: nil, on: p.id == store.activeID) { store.activeID = p.id }
            }
            GlowButton(title: "New Profile", symbol: "plus") { store.newProfile() }.disabled(store.profiles.count >= Store.maxProfiles).padding(.top, 6)
            Spacer()
            Text("Name").font(.caption).foregroundStyle(.secondary)
            ThemedField(placeholder: "Name", text: Binding(get: { store.active.name }, set: { store.rename(store.activeID, $0) }))
            GlowButton(title: "Delete Profile", symbol: "trash", destructive: true) { store.delete(store.activeID) }.disabled(store.profiles.count < 2)
        }
        .padding(.horizontal, 14).padding(.top, 44).padding(.bottom, 14)
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.editingNotch ? "In the notch" : "On the dock · \(store.active.name)").font(.system(size: 15, weight: .bold))
                Spacer()
                Segmented(options: [(false, "Dock"), (true, "Notch")], selection: $store.editingNotch).frame(width: 180)
            }
            if items.isEmpty {
                Text("Nothing here yet. Click a widget below to add it.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                List {
                    ForEach(items) { item in
                        HStack {
                            Image(systemName: item.kind.symbol).frame(width: 22)
                            Text(item.kind.title)
                            if !item.kind.available { Text("not available on this Mac").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            IconButton(symbol: "chevron.up", label: "Move \(item.kind.title) left") { store.move(item.id, by: -1) }
                            IconButton(symbol: "chevron.down", label: "Move \(item.kind.title) right") { store.move(item.id, by: 1) }
                            IconButton(symbol: "xmark", label: "Remove \(item.kind.title)") { store.remove(item.id) }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6).card(radius: 12)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
                    }
                    .onMove { store.move(from: $0, to: $1, inNotch: store.editingNotch) }
                }
                .listStyle(.plain).scrollContentBackground(.hidden).frame(height: 190)
            }
            Text("Add widgets").font(.system(size: 15, weight: .bold)).padding(.top, 4)
            ThemedField(placeholder: "Search widgets", text: $query, symbol: "magnifyingglass")
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { kind in
                        Button { store.add(kind, toNotch: store.editingNotch) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: kind.symbol).font(.system(size: 18)).frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(kind.title).font(.system(size: 12, weight: .semibold))
                                    Text(kind.category).font(.system(size: 10)).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10).contentShape(Rectangle())
                            .card(radius: 14)
                        }
                        .buttonStyle(.plain).disabled(!kind.available).opacity(kind.available ? 1 : 0.4)
                        .accessibilityLabel("Add \(kind.title) to the \(store.editingNotch ? "notch" : "dock")")
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 40).padding(.bottom, 14)
    }

    private var items: [Item] { store.editingNotch ? store.notchItems : store.active.items }

    private var filtered: [WidgetKind] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = WidgetKind.allCases.filter(\.addable)
        return q.isEmpty ? all : all.filter { $0.title.lowercased().contains(q) || $0.category.lowercased().contains(q) }
    }
}

/// Custom popover for the menu bar icon (no native menu).
struct MenuView: View {
    let close: () -> Void
    let reset: () -> Void
    @State private var login = LoginItem.enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row("Widgets & Profiles…", "square.grid.2x2") { close(); Browser.show() }
            row("Settings…", "gearshape") { close(); Windows.show("settings", title: "WidgetDock Settings", size: NSSize(width: 680, height: 480), SettingsView()) }
            row("Reset Position", "arrow.counterclockwise") { close(); reset() }
            HStack {
                Label("Launch at Login", systemImage: "arrow.up.right.square")
                Spacer()
                ThemedToggle(label: "Launch at Login", isOn: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.enabled }))
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            Divider()
            row("Quit WidgetDock", "power") { NSApp.terminate(nil) }
        }
        .padding(8).frame(width: 240).fontDesign(.rounded)
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity, alignment: .leading).padding(8).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
