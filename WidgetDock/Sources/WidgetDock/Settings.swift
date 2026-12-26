import Foundation
import SwiftUI

enum Tone: String, CaseIterable { case auto, dark, light }
enum Units: String, CaseIterable { case auto, celsius, fahrenheit }

/// Look of the bar: plate tint, how dark/frosted it is, how glossy the tiles are, and an optional single ring color.
enum Preset: String, CaseIterable, Identifiable {
    case glass, ember, aurora, midnight, plain
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var tint: [Color] {
        switch self {
        case .glass: [.orange, .purple, .teal]
        case .ember: [.orange, .red, .brown]
        case .aurora: [.mint, .blue, .purple]
        case .midnight: [.indigo, .blue, .black]
        case .plain: [.clear, .clear, .clear]
        }
    }
    var strength: Double { self == .ember ? 1.25 : self == .plain ? 0 : 1 }
    var base: Double { self == .ember ? 0.5 : self == .midnight ? 0.55 : 0.42 } // black under the glass, dark style only
    var frosted: Bool { self != .plain }
    var gloss: Double { self == .plain ? 0.5 : 1 }
    var ring: Color? { switch self { case .ember: .orange; case .midnight: .cyan; default: nil } }
}

/// All user preferences. Values are clamped on assignment and saved immediately.
@MainActor final class Settings: ObservableObject {
    static let shared = Settings()
    static let maxPins = 4
    static let defaultPins = ["com.apple.Safari", "com.apple.Music", "com.apple.finder", "com.apple.mail"]
    private let d: UserDefaults

    @Published var scale: Double { didSet { let c = min(1.4, max(0.7, scale)); if c != scale { scale = c; return }; d.set(scale, forKey: "scale") } }
    @Published var spacing: Double { didSet { let c = min(14, max(2, spacing)); if c != spacing { spacing = c; return }; d.set(spacing, forKey: "spacing") } }
    @Published var preset: Preset { didSet { d.set(preset.rawValue, forKey: "preset") } }
    @Published var tone: Tone { didSet { d.set(tone.rawValue, forKey: "tone") } }
    @Published var monochrome: Bool { didSet { d.set(monochrome, forKey: "monochrome") } }
    @Published var tileBackgrounds: Bool { didSet { d.set(tileBackgrounds, forKey: "tileBackgrounds") } }
    @Published var weatherCity: String { didSet { d.set(weatherCity, forKey: "weatherCity") } }
    @Published var units: Units { didSet { d.set(units.rawValue, forKey: "units") } }
    @Published private(set) var pinnedApps: [String] { didSet { d.set(pinnedApps, forKey: "pinnedApps") } }
    @Published var snap: Bool { didSet { d.set(snap, forKey: "snap") } }
    @Published var clipboardHistory: Bool { didSet { d.set(clipboardHistory, forKey: "clipboardHistory") } }
    @Published var notch: Bool { didSet { d.set(notch, forKey: "notch") } }
    @Published var avoidDock: Bool { didSet { d.set(avoidDock, forKey: "avoidDock") } }
    @Published var fadeOverText: Bool { didSet { d.set(fadeOverText, forKey: "fadeOverText") } }
    @Published var hideShortcut: Bool { didSet { d.set(hideShortcut, forKey: "hideShortcut") } }
    @Published var profileShortcuts: Bool { didSet { d.set(profileShortcuts, forKey: "profileShortcuts") } }

    init(defaults: UserDefaults = .standard) {
        d = defaults
        func flag(_ k: String, _ def: Bool) -> Bool { defaults.object(forKey: k) as? Bool ?? def }
        scale = defaults.object(forKey: "scale") as? Double ?? 1
        spacing = defaults.object(forKey: "spacing") as? Double ?? 6
        preset = Preset(rawValue: defaults.string(forKey: "preset") ?? "") ?? .glass
        tone = Tone(rawValue: defaults.string(forKey: "tone") ?? "") ?? .dark
        monochrome = flag("monochrome", false)
        tileBackgrounds = flag("tileBackgrounds", true)
        weatherCity = defaults.string(forKey: "weatherCity") ?? "London"
        units = Units(rawValue: defaults.string(forKey: "units") ?? "") ?? .auto
        let pins = defaults.stringArray(forKey: "pinnedApps") ?? []
        pinnedApps = Array((pins.isEmpty ? Self.defaultPins : pins).prefix(Self.maxPins))
        snap = flag("snap", true)
        clipboardHistory = flag("clipboardHistory", true)
        notch = flag("notch", true)
        avoidDock = flag("avoidDock", true)
        fadeOverText = flag("fadeOverText", true)
        hideShortcut = flag("hideShortcut", true)
        profileShortcuts = flag("profileShortcuts", true)
    }

    var temperatureUnit: String {
        switch units {
        case .celsius: "celsius"
        case .fahrenheit: "fahrenheit"
        case .auto: Locale.current.measurementSystem == .us ? "fahrenheit" : "celsius"
        }
    }

    func accent(_ c: Color) -> Color { monochrome ? .primary : (c == .red ? c : preset.ring ?? c) } // low-battery red stays red

    func pin(_ id: String) { if pinnedApps.count < Self.maxPins, !pinnedApps.contains(id) { pinnedApps.append(id) } }
    func unpin(_ id: String) { pinnedApps.removeAll { $0 == id } }
    func movePin(_ id: String, by delta: Int) {
        guard let i = pinnedApps.firstIndex(of: id), pinnedApps.indices.contains(i + delta) else { return }
        pinnedApps.swapAt(i, i + delta)
    }

    func resetAppearance() { preset = .glass; scale = 1; spacing = 6; tone = .dark; monochrome = false; tileBackgrounds = true }
}
