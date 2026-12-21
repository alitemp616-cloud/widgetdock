import AppKit
import CoreWLAN
import Foundation
import IOKit.ps

/// Repeating timer that stops itself once its owner (a tile's model) is gone, so removing a widget stops its polling.
@MainActor func poll<T: AnyObject>(_ owner: T, every seconds: TimeInterval, _ work: @escaping @MainActor (T) -> Void) {
    Timer.scheduledTimer(withTimeInterval: seconds, repeats: true) { [weak owner] t in
        guard let owner else { t.invalidate(); return }
        Task { @MainActor in work(owner) }
    }
}

// MARK: Weather (Open-Meteo or wttr.in: both free, no key; Open-Meteo is non-commercial use only)

func weatherSymbol(_ code: Int) -> String {
    switch code {
    case 0: return "sun.max.fill"
    case 1, 2: return "cloud.sun.fill"
    case 3: return "cloud.fill"
    case 45, 48: return "cloud.fog.fill"
    case 51...57: return "cloud.drizzle.fill"
    case 61...67: return "cloud.rain.fill"
    case 71...77, 85, 86: return "snowflake"
    case 80...82: return "cloud.heavyrain.fill"
    case 95...99: return "cloud.bolt.rain.fill"
    default: return "cloud.fill"
    }
}

/// wttr.in uses World Weather Online codes.
func wwoSymbol(_ code: Int) -> String {
    switch code {
    case 113: return "sun.max.fill"
    case 116: return "cloud.sun.fill"
    case 143, 248, 260: return "cloud.fog.fill"
    case 176, 263, 266, 293, 296, 353: return "cloud.drizzle.fill"
    case 299, 302, 305, 308, 356, 359: return "cloud.heavyrain.fill"
    case 179, 182, 185, 227, 230, 323...338, 350, 362...377: return "snowflake"
    case 200, 386...395: return "cloud.bolt.rain.fill"
    default: return "cloud.fill"
    }
}

enum WeatherSource: String, CaseIterable { case openMeteo = "openmeteo", wttr = "wttr"
    var name: String { self == .openMeteo ? "Open-Meteo" : "wttr.in" }
}

struct DayForecast: Identifiable { let id = UUID(); let label: String; let symbol: String; let high: Int }

private struct Geo: Decodable { struct R: Decodable { let latitude, longitude: Double }; let results: [R]? }
private struct Forecast: Decodable {
    struct Current: Decodable { let temperature_2m: Double }
    struct Daily: Decodable { let time: [String]; let weather_code: [Int]; let temperature_2m_max: [Double] }
    let current: Current; let daily: Daily
}

@MainActor final class WeatherModel: ObservableObject {
    @Published var temp = "--°"
    @Published var days: [DayForecast] = []
    private var city = "", source = WeatherSource.openMeteo
    /// Called by the tile whenever its widget settings change.
    func configure(city: String, source: WeatherSource) {
        guard city != self.city || source != self.source else { return }
        self.city = city; self.source = source; Task { await load() }
    }

    func reload() { Task { await load() } }
    func start() { poll(self, every: 1800) { m in Task { await m.load() } } }

    private func load() async {
        guard !city.isEmpty else { return }
        do { if source == .wttr { try await loadWttr() } else { try await loadOpenMeteo() } } catch { /* keep last values; retry on next timer tick */ }
    }

    private struct Wttr: Decodable {
        struct Cur: Decodable { let temp_C: String; let temp_F: String }
        struct Hour: Decodable { let weatherCode: String }
        struct Day: Decodable { let date: String; let maxtempC: String; let maxtempF: String; let hourly: [Hour] }
        let current_condition: [Cur]; let weather: [Day]
    }
    private func loadWttr() async throws {
        let q = city.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? city
        let (d, _) = try await URLSession.shared.data(from: URL(string: "https://wttr.in/\(q)?format=j1")!)
        let w = try JSONDecoder().decode(Wttr.self, from: d)
        guard let cur = w.current_condition.first else { temp = "?"; return }
        let f = Settings.shared.temperatureUnit == "fahrenheit"
        temp = "\(f ? cur.temp_F : cur.temp_C)°"
        let inFmt = DateFormatter(); inFmt.dateFormat = "yyyy-MM-dd"
        let outFmt = DateFormatter(); outFmt.dateFormat = "EEE"
        days = w.weather.dropFirst().prefix(3).map { day in
            DayForecast(label: inFmt.date(from: day.date).map(outFmt.string) ?? "",
                        symbol: wwoSymbol(Int(day.hourly.dropFirst(4).first?.weatherCode ?? "") ?? 0),
                        high: Int(f ? day.maxtempF : day.maxtempC) ?? 0)
        }
    }

    private func loadOpenMeteo() async throws {
        do {
            let q = city.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? city
            let (g, _) = try await URLSession.shared.data(from: URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(q)&count=1")!)
            guard let place = try JSONDecoder().decode(Geo.self, from: g).results?.first else { temp = "?"; return }
            let unit = Settings.shared.temperatureUnit
            let url = "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)&current=temperature_2m&daily=weather_code,temperature_2m_max&timezone=auto&forecast_days=4&temperature_unit=\(unit)"
            let (d, _) = try await URLSession.shared.data(from: URL(string: url)!)
            let f = try JSONDecoder().decode(Forecast.self, from: d)
            temp = "\(Int(f.current.temperature_2m.rounded()))°"
            let inFmt = DateFormatter(); inFmt.dateFormat = "yyyy-MM-dd"
            let outFmt = DateFormatter(); outFmt.dateFormat = "EEE"
            days = (1..<min(4, f.daily.time.count)).map { i in
                DayForecast(label: inFmt.date(from: f.daily.time[i]).map(outFmt.string) ?? "",
                            symbol: weatherSymbol(f.daily.weather_code[i]),
                            high: Int(f.daily.temperature_2m_max[i].rounded()))
            }
        }
    }
}

// MARK: Now Playing (Music + Spotify via AppleScript; no private APIs)

struct Track { var title, artist: String; var position, duration: Double; var playing: Bool; var artURL: URL?; var app: String }

func parseTrack(_ s: String, app: String) -> Track? {
    let f = s.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\t")
    guard f.count >= 5 else { return nil }
    func num(_ x: String) -> Double { Double(x.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    let dur = app == "Spotify" ? num(f[4]) / 1000 : num(f[4]) // Spotify reports milliseconds
    return Track(title: f[1], artist: f[2], position: num(f[3]), duration: dur,
                 playing: f[0] == "playing", artURL: f.count > 5 ? URL(string: f[5]) : nil, app: app)
}

private func osascript(_ script: String) -> String? {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); p.arguments = ["-e", script]
    let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
    guard (try? p.run()) != nil else { return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return p.terminationStatus == 0 ? String(data: data, encoding: .utf8) : nil
}

@MainActor final class NowPlayingModel: ObservableObject {
    @Published var track: Track?
    private let players: [(id: String, name: String, script: String)] = [
        ("com.spotify.client", "Spotify", """
         tell application "Spotify"
           if player state is stopped then return "stopped"
           return (player state as text) & tab & (name of current track) & tab & (artist of current track) & tab & (player position as text) & tab & (duration of current track as text) & tab & (artwork url of current track)
         end tell
         """),
        ("com.apple.Music", "Music", """
         tell application "Music"
           if player state is stopped then return "stopped"
           return (player state as text) & tab & (name of current track) & tab & (artist of current track) & tab & (player position as text) & tab & (duration of current track as text)
         end tell
         """),
    ]

    func start() {
        refresh()
        poll(self, every: 2) { $0.refresh() }
    }

    func refresh() {
        // Only ask apps that are already running; osascript would otherwise launch them.
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let active = players.filter { running.contains($0.id) }
        DispatchQueue.global().async {
            let tracks = active.compactMap { p in osascript(p.script).flatMap { parseTrack($0, app: p.name) } }
            let best = tracks.first(where: \.playing) ?? tracks.first
            DispatchQueue.main.async { self.track = best }
        }
    }

    func send(_ command: String) {
        guard let app = track?.app else { return }
        DispatchQueue.global().async {
            _ = osascript("tell application \"\(app)\" to \(command)")
            DispatchQueue.main.async { self.refresh() }
        }
    }
}

// MARK: System

@MainActor final class CPUModel: ObservableObject {
    @Published var usage = 0
    private var prev: (busy: UInt32, total: UInt32)?

    func start() {
        sample()
        poll(self, every: 2) { $0.sample() }
    }

    private func sample() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return }
        let t = info.cpu_ticks // (user, system, idle, nice)
        let busy = t.0 &+ t.1 &+ t.3, total = busy &+ t.2
        if let p = prev, total != p.total { usage = Int(Double(busy &- p.busy) / Double(total &- p.total) * 100) }
        prev = (busy, total)
    }
}

enum Battery {
    /// nil on Macs without a battery.
    static func read() -> (percent: Int, charging: Bool)? {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cap = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            return (cap, d[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }
}

@MainActor final class BatteryModel: ObservableObject {
    @Published var percent = 0
    @Published var charging = false
    func start() {
        update()
        poll(self, every: 30) { $0.update() }
    }
    private func update() { if let b = Battery.read() { percent = b.percent; charging = b.charging } }
}

// MARK: Pinned apps + running state

@MainActor final class AppsModel: ObservableObject {
    @Published var running = Set<String>()
    init() {
        refresh()
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.refresh() } }
        }
    }
    private func refresh() { running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) }

    func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
    func name(_ id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id
    }
    func open(_ id: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

@MainActor final class MemoryModel: ObservableObject {
    @Published var percent = 0
    @Published var usedGB = 0.0
    var totalGB: Double { Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824 }
    func start() { sample(); poll(self, every: 3) { $0.sample() } }
    private func sample() {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return }
        let used = (UInt64(vm.active_count) + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * UInt64(getpagesize())
        percent = min(100, Int(Double(used) / Double(ProcessInfo.processInfo.physicalMemory) * 100))
        usedGB = Double(used) / 1_073_741_824
    }
}

@MainActor final class DiskModel: ObservableObject {
    @Published var percent = 0
    @Published var usedGB = 0.0
    func start() { sample(); poll(self, every: 60) { $0.sample() } }
    private func sample() {
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = v.volumeTotalCapacity, total > 0, let free = v.volumeAvailableCapacityForImportantUsage else { return }
        let used = Double(total) - Double(free)
        percent = min(100, max(0, Int(used / Double(total) * 100))); usedGB = used / 1_073_741_824
    }
}

/// Wi-Fi signal from CoreWLAN. The network name needs Location permission on recent macOS, so only signal and speed are shown.
@MainActor final class WifiModel: ObservableObject {
    @Published var quality = 0.0   // 0...1 from RSSI (-90 dBm = 0, -30 dBm = 1)
    @Published var connected = false
    @Published var mbps = 0
    func start() { sample(); poll(self, every: 3) { $0.sample() } }
    private func sample() {
        guard let i = CWWiFiClient.shared().interface(), i.powerOn(), i.rssiValue() != 0 else { connected = false; quality = 0; mbps = 0; return }
        connected = true; quality = min(1, max(0, Double(i.rssiValue() + 90) / 60)); mbps = Int(i.transmitRate())
    }
}

/// Habit tracker sync: reads the days you did it from a URL on your own website (GET, JSON).
/// Accepted: ["2026-12-20", ...], {"done": [...]} or {"days": [...]}; entries are "yyyy-MM-dd" strings or day-of-month numbers for this month.
@MainActor final class HabitModel: ObservableObject {
    @Published var remote = Set<String>()
    @Published var failed = false
    private var url = ""

    static func allowed(_ s: String) -> URL? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespaces)), let host = u.host else { return nil }
        return u.scheme == "https" || (u.scheme == "http" && ["localhost", "127.0.0.1"].contains(host)) ? u : nil
    }
    func configure(url: String) {
        guard url != self.url else { return }
        self.url = url; remote = []; failed = false
        Task { await fetch() }
    }
    func start() { poll(self, every: 900) { m in Task { await m.fetch() } } }

    private func fetch() async {
        guard !url.isEmpty else { return }
        guard let u = Self.allowed(url) else { failed = true; return }
        do {
            var req = URLRequest(url: u); req.cachePolicy = .reloadIgnoringLocalCacheData; req.timeoutInterval = 15
            let (d, _) = try await URLSession.shared.data(for: req)
            remote = try Self.parse(d); failed = false
        } catch { failed = true }
    }

    static func parse(_ d: Data, now: Date = Date()) throws -> Set<String> {
        let json = try JSONSerialization.jsonObject(with: d)
        let raw = (json as? [Any]) ?? ((json as? [String: Any]).flatMap { $0["done"] ?? $0["days"] } as? [Any]) ?? []
        let cal = Calendar.current
        return Set(raw.compactMap { e -> String? in
            if let s = e as? String, s.count >= 10 { return String(s.prefix(10)) }
            if let n = e as? Int, n >= 1, n <= 31 { let c = cal.dateComponents([.year, .month], from: now); return dayKey(c.year!, c.month!, n) }
            return nil
        })
    }
}
