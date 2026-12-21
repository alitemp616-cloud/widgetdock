import AppKit
import ServiceManagement
import SwiftUI

/// Widget browser + profile manager window.
enum Browser {
    @MainActor static func show() { Windows.show("browser", title: "WidgetDock: Widgets & Profiles", size: NSSize(width: 760, height: 540), BrowserView()) }
}

struct BrowserView: View {
    @ObservedObject var store = Store.shared
    @State private var query = ""

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 200)
            Divider()
            main
        }
        .frame(width: 760, height: 540)
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Profiles").font(.headline)
            ForEach(store.profiles) { p in
                let on = p.id == store.activeID
                Button { store.activeID = p.id } label: {
                    HStack { Text(p.name).lineLimit(1); Spacer(); if on { Image(systemName: "checkmark") } }
                        .padding(8).contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.white.opacity(0.14) : .clear))
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
            Button("New Profile") { store.newProfile() }.disabled(store.profiles.count >= Store.maxProfiles)
            Spacer()
            Text("Name").font(.caption).foregroundStyle(.secondary)
            TextField("Name", text: Binding(get: { store.active.name }, set: { store.rename(store.activeID, $0) }))
            Button("Delete Profile", role: .destructive) { store.delete(store.activeID) }.disabled(store.profiles.count < 2)
        }
        .padding(14)
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("On the bar · \(store.active.name)").font(.headline)
            if store.active.items.isEmpty {
                Text("Nothing here yet. Click a widget below to add it.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                List {
                    ForEach(store.active.items) { item in
                        HStack {
                            Image(systemName: item.kind.symbol).frame(width: 22)
                            Text(item.kind.title)
                            if !item.kind.available { Text("not available on this Mac").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            rowButton("chevron.up", "Move \(item.kind.title) left") { store.move(item.id, by: -1) }
                            rowButton("chevron.down", "Move \(item.kind.title) right") { store.move(item.id, by: 1) }
                            rowButton("xmark.circle.fill", "Remove \(item.kind.title)") { store.remove(item.id) }
                        }
                    }
                    .onMove { store.move(from: $0, to: $1) }
                }
                .frame(height: 190)
            }
            Text("Add widgets").font(.headline)
            TextField("Search widgets", text: $query)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { kind in
                        Button { store.add(kind) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: kind.symbol).font(.system(size: 18)).frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(kind.title).font(.system(size: 12, weight: .semibold))
                                    Text(kind.category).font(.system(size: 10)).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10).contentShape(Rectangle())
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain).disabled(!kind.available).opacity(kind.available ? 1 : 0.4)
                        .accessibilityLabel("Add \(kind.title)")
                    }
                }
            }
        }
        .padding(14)
    }

    private var filtered: [WidgetKind] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? WidgetKind.allCases : WidgetKind.allCases.filter { $0.title.lowercased().contains(q) || $0.category.lowercased().contains(q) }
    }

    private func rowButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(.borderless).accessibilityLabel(label)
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
            Toggle("Launch at Login", isOn: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.enabled }))
                .padding(.horizontal, 8).padding(.vertical, 4)
            Divider()
            row("Quit WidgetDock", "power") { NSApp.terminate(nil) }
        }
        .padding(8).frame(width: 220)
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity, alignment: .leading).padding(8).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
