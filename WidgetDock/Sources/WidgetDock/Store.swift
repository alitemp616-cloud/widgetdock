import Foundation
import SwiftUI

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, weather, apps, cpu, memory, battery, nowPlaying, dayProgress, monthDots
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clock: "Clock"; case .weather: "Weather"; case .apps: "Apps"; case .cpu: "CPU"; case .memory: "Memory"
        case .battery: "Battery"; case .nowPlaying: "Now Playing"; case .dayProgress: "Day Progress"; case .monthDots: "Month Progress"
        }
    }
    var category: String {
        switch self {
        case .clock: "Clocks"; case .weather: "Weather"; case .apps: "Apps"; case .cpu, .memory, .battery: "System"
        case .nowPlaying: "Media"; case .dayProgress, .monthDots: "Progress"
        }
    }
    var symbol: String {
        switch self {
        case .clock: "clock"; case .weather: "cloud.sun"; case .apps: "square.grid.2x2"; case .cpu: "cpu"; case .memory: "memorychip"
        case .battery: "battery.100"; case .nowPlaying: "music.note"; case .dayProgress: "sun.max"; case .monthDots: "calendar"
        }
    }
    /// Battery only exists on laptops.
    var available: Bool { self == .battery ? Battery.read() != nil : true }
}

struct Item: Codable, Identifiable, Equatable { var id = UUID(); var kind: WidgetKind }
struct Profile: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var items: [Item] }

@MainActor final class Store: ObservableObject {
    static let shared = Store()
    static let maxProfiles = 8, maxNameLength = 24

    @Published private(set) var profiles: [Profile]
    @Published var activeID: UUID { didSet { defaults.set(activeID.uuidString, forKey: "activeProfile") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: "profiles.v1").flatMap { try? JSONDecoder().decode([Profile].self, from: $0) }
        let initial = (saved?.isEmpty == false) ? saved! : [Profile(name: "Main", items: [.clock, .weather, .apps, .cpu, .battery, .nowPlaying].map { Item(kind: $0) })]
        profiles = initial
        let id = defaults.string(forKey: "activeProfile").flatMap(UUID.init)
        activeID = initial.contains { $0.id == id } ? id! : initial[0].id
    }

    var active: Profile { profiles.first { $0.id == activeID } ?? profiles[0] }

    private func save() { defaults.set(try? JSONEncoder().encode(profiles), forKey: "profiles.v1") }
    private func editActive(_ f: (inout Profile) -> Void) {
        guard let i = profiles.firstIndex(where: { $0.id == activeID }) else { return }
        f(&profiles[i]); save()
    }

    func add(_ kind: WidgetKind) { editActive { $0.items.append(Item(kind: kind)) } }
    func remove(_ id: UUID) { editActive { $0.items.removeAll { $0.id == id } } }
    func move(from: IndexSet, to: Int) { editActive { $0.items.move(fromOffsets: from, toOffset: to) } }
    func move(_ id: UUID, by d: Int) {
        editActive { p in
            guard let i = p.items.firstIndex(where: { $0.id == id }), p.items.indices.contains(i + d) else { return }
            p.items.swapAt(i, i + d)
        }
    }

    func newProfile() {
        guard profiles.count < Self.maxProfiles else { return }
        let p = Profile(name: "Profile \(profiles.count + 1)", items: [])
        profiles.append(p); save(); activeID = p.id
    }
    func rename(_ id: UUID, _ name: String) {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[i].name = String(name.prefix(Self.maxNameLength)); save()
    }
    func delete(_ id: UUID) {
        guard profiles.count > 1 else { return } // at least one profile must remain
        profiles.removeAll { $0.id == id }; save()
        if activeID == id { activeID = profiles[0].id }
    }
}
