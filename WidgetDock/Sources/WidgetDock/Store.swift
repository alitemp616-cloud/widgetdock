import Foundation
import SwiftUI

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, weather, apps, cpu, memory, battery, nowPlaying, dayProgress, monthDots, stats, claude, volume, brightness // cpu, memory, battery are legacy: folded into stats
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clock: "Clock"; case .weather: "Weather"; case .apps: "Apps"; case .cpu: "CPU"; case .memory: "Memory"
        case .battery: "Battery"; case .nowPlaying: "Now Playing"; case .dayProgress: "Day Progress"; case .monthDots: "Habit Tracker"
        case .stats: "Stats"; case .claude: "Claude Usage"; case .volume: "Volume"; case .brightness: "Brightness"
        }
    }
    var category: String {
        switch self {
        case .clock: "Clocks"; case .weather: "Weather"; case .apps: "Apps"; case .cpu, .memory, .battery, .stats: "System"
        case .nowPlaying: "Media"; case .dayProgress, .monthDots: "Progress"; case .claude: "AI"; case .volume, .brightness: "Controls"
        }
    }
    var symbol: String {
        switch self {
        case .clock: "clock"; case .weather: "cloud.sun"; case .apps: "square.grid.2x2"; case .cpu: "cpu"; case .memory: "memorychip"
        case .battery: "battery.100"; case .nowPlaying: "music.note"; case .dayProgress: "sun.max"; case .monthDots: "checkmark.circle"
        case .stats: "gauge.with.dots.needle.67percent"; case .claude: "sparkle"; case .volume: "speaker.wave.2"; case .brightness: "sun.max"
        }
    }
    /// Battery only exists on laptops.
    var available: Bool { self == .battery ? Battery.read() != nil : self == .brightness ? DisplayBrightness.get() != nil : true }
    /// What the widget browser offers: the legacy single-metric widgets are replaced by Stats.
    var addable: Bool { ![.cpu, .memory, .battery].contains(self) }
}

/// Apple-style widget sizes. Every size is as tall as the bar's tiles: small is a square block, the rest get wider and show more.
enum WidgetSize: String, CaseIterable, Identifiable {
    case s, m, l, xl
    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
    var title: String { ["s": "Small", "m": "Medium", "l": "Large", "xl": "Extra large"][rawValue]! }
}

extension WidgetKind {
    /// The sizes each widget can take. `defaultSize` keeps today's look until you pick another.
    var sizes: [WidgetSize] {
        switch self {
        case .clock: [.s, .m, .l]
        case .weather, .monthDots, .dayProgress: [.s, .m]
        case .apps: [.s, .m, .l]
        case .stats, .cpu, .memory, .battery: [.s, .m, .l]
        case .claude: [.s, .m, .l]
        case .nowPlaying: [.s, .m, .l, .xl]
        case .volume, .brightness: [.m, .l]
        }
    }
    var defaultSize: WidgetSize { self == .nowPlaying ? .xl : self == .dayProgress ? .s : .m }
}

extension Item {
    var size: WidgetSize {
        if let s = WidgetSize(rawValue: config["size"] ?? ""), kind.sizes.contains(s) { return s }
        if kind == .apps { let n = config["apps"] != nil ? list("apps").count : 4; return n == 2 ? .m : .s } // as before: 1, 3 or 4 apps were square-ish, two sat side by side
        return kind.defaultSize
    }
}

/// One widget on a profile's bar. `config` holds that widget's own settings (apps, metrics, city, habit days...).
struct Item: Codable, Identifiable, Equatable {
    var id = UUID(); var kind: WidgetKind; var config: [String: String] = [:]
    init(kind: WidgetKind, config: [String: String] = [:]) { self.kind = kind; self.config = config }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); kind = try c.decode(WidgetKind.self, forKey: .kind)
        config = try c.decodeIfPresent([String: String].self, forKey: .config) ?? [:]
    }
    func list(_ key: String) -> [String] { (config[key] ?? "").split(separator: ",").map(String.init) }
}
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
        let fresh = [Profile(name: "Main", items: [Item(kind: .clock), Item(kind: .weather), Item(kind: .apps),
                                                   Item(kind: .stats, config: ["metrics": "cpu,ram,battery"]), Item(kind: .nowPlaying)])]
        let initial = (saved?.isEmpty == false) ? Self.migrated(saved!) : fresh
        profiles = initial
        let id = defaults.string(forKey: "activeProfile").flatMap(UUID.init)
        activeID = initial.contains { $0.id == id } ? id! : initial[0].id
    }

    /// Old profiles had separate CPU, Memory and Battery widgets; fold them into one Stats widget where the first one was.
    static func migrated(_ ps: [Profile]) -> [Profile] {
        let legacy: [WidgetKind: String] = [.cpu: "cpu", .memory: "ram", .battery: "battery"]
        return ps.map { p in
            var p = p
            let old = p.items.filter { legacy[$0.kind] != nil }
            guard let first = old.first, let at = p.items.firstIndex(of: first) else { return p }
            p.items.removeAll { legacy[$0.kind] != nil }
            p.items.insert(Item(kind: .stats, config: ["metrics": old.compactMap { legacy[$0.kind] }.joined(separator: ",")]), at: min(at, p.items.count))
            return p
        }
    }

    var active: Profile { profiles.first { $0.id == activeID } ?? profiles[0] }

    private func save() { defaults.set(try? JSONEncoder().encode(profiles), forKey: "profiles.v1") }
    private func editActive(_ f: (inout Profile) -> Void) {
        guard let i = profiles.firstIndex(where: { $0.id == activeID }) else { return }
        f(&profiles[i]); save()
    }

    func add(_ kind: WidgetKind) { editActive { $0.items.append(Item(kind: kind)) } }
    func item(_ id: UUID) -> Item? { active.items.first { $0.id == id } }
    func setConfig(_ id: UUID, _ key: String, _ value: String?) {
        editActive { p in
            guard let i = p.items.firstIndex(where: { $0.id == id }), p.items[i].config[key] != value else { return }
            p.items[i].config[key] = value
        }
    }
    /// Habit tracker: mark or unmark a day ("yyyy-MM-dd"). Keeps the last 400 days.
    func toggleDay(_ id: UUID, _ day: String) {
        guard let it = item(id) else { return }
        var days = Set(it.list("done"))
        if !days.insert(day).inserted { days.remove(day) }
        setConfig(id, "done", days.sorted().suffix(400).joined(separator: ","))
    }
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
