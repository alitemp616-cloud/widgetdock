import AppKit
import CoreAudio
import Security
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

// MARK: Now Playing (anything: browsers, Music, Spotify, video apps)
// Reads the system's Now Playing info through the private MediaRemote framework. Since macOS 15.4 only Apple-signed processes may do that,
// so a small helper library (Helper/wdnp.m) runs inside /usr/bin/perl and talks to us over stdin/stdout. If a future macOS blocks this,
// the widget shows "Not playing" instead of crashing.

struct Track {
    var title: String, artist: String, app: String
    var duration: Double, elapsed: Double, received: Date
    var playing: Bool
    var art: NSImage?
    func position(at now: Date) -> Double {
        let p = elapsed + (playing ? now.timeIntervalSince(received) : 0)
        return duration > 0 ? min(duration, max(0, p)) : max(0, p)
    }
}

/// "com.google.Chrome.helper.Renderer" -> "Google Chrome": drop trailing parts until an installed app matches.
func appName(forBundle id: String) -> String {
    var parts = id.split(separator: ".").map(String.init)
    while parts.count >= 2 {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: parts.joined(separator: ".")) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        parts.removeLast()
    }
    return id
}

private struct NPMessage: Decodable {
    var title, artist, bundle, artKey, art, error: String?
    var playing, none: Bool?
    var duration, elapsed: Double?
}

@MainActor final class NowPlayingModel: ObservableObject {
    /// One helper process for the whole app: the bar's widget and the notch both use this.
    static let shared = NowPlayingModel()
    private var started = false
    @Published var track: Track?
    @Published var unavailable = false
    private var proc: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var artKey = "", art: NSImage?

    func start() {
        guard !started else { return }
        started = true
        launch()
        poll(self, every: 5) { if $0.proc?.isRunning != true { $0.launch() } } // restart if the helper died
    }
    deinit { proc?.terminate() }

    private func launch() {
        guard let lib = Bundle.main.url(forResource: "libwdnp", withExtension: "dylib") else { unavailable = true; return }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", "use DynaLoader; my $l = DynaLoader::dl_load_file($ARGV[0], 0) or exit 1; my $s = DynaLoader::dl_find_symbol($l, 'wd_np_run') or exit 1; &{DynaLoader::dl_install_xsub('main::wd_np_run', $s)};", lib.path]
        let out = Pipe(), inp = Pipe()
        p.standardOutput = out; p.standardInput = inp; p.standardError = Pipe()
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            Task { @MainActor in self?.receive(d) }
        }
        do { try p.run() } catch { unavailable = true; return }
        proc = p; input = inp.fileHandleForWriting; buffer = Data(); unavailable = false
    }

    private func receive(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex..<nl]; buffer = Data(buffer[buffer.index(after: nl)...])
            handle(Data(line))
        }
    }

    func handle(_ line: Data) {
        guard let m = try? JSONDecoder().decode(NPMessage.self, from: line) else { return }
        if m.error != nil { unavailable = true; track = nil; return }
        guard m.none != true, let title = m.title else { track = nil; artKey = ""; art = nil; return }
        if let key = m.artKey, key != artKey { artKey = key; art = m.art.flatMap { Data(base64Encoded: $0) }.flatMap(NSImage.init(data:)) }
        track = Track(title: title, artist: m.artist ?? "", app: appName(forBundle: m.bundle ?? ""), duration: m.duration ?? 0,
                      elapsed: m.elapsed ?? 0, received: Date(), playing: m.playing ?? false, art: art)
    }

    /// play | pause | toggle | next | prev | skip <seconds>
    func send(_ command: String) { try? input?.write(contentsOf: Data((command + "\n").utf8)) }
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
    static func read() -> (percent: Int, charging: Bool, plugged: Bool)? {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cap = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            return (cap, d[kIOPSIsChargingKey] as? Bool ?? false, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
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

/// Secrets (the habit site's API key) live in the Keychain, not in the profile data.
enum Keychain {
    private static func query(_ account: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "WidgetDock", kSecAttrAccount as String: account] }
    static func get(_ account: String) -> String? {
        var q = query(account); q[kSecReturnData as String] = true
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ account: String, _ value: String) {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return }
        var q = query(account); q[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Habit tracker sync. Two modes:
/// - With an API key (Keychain): reads the account on the Habit Journal site (`<site>/api/data`, read-only key) and marks a day done when that day's goal is met.
/// - Without one: reads the days from a plain URL (GET, JSON): ["2026-12-20", ...], {"done": [...]} or {"days": [...]}; entries are "yyyy-MM-dd" strings or day-of-month numbers for this month.
@MainActor final class HabitModel: ObservableObject {
    @Published var remote = Set<String>()
    @Published var failed = false
    private var url = "", sig = ""
    static let defaultSite = "https://habit-journal-kappa.vercel.app"

    static func allowed(_ s: String) -> URL? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespaces)), let host = u.host else { return nil }
        return u.scheme == "https" || (u.scheme == "http" && ["localhost", "127.0.0.1"].contains(host)) ? u : nil
    }
    /// `id` is the widget's id (its Keychain account); `sync` changes whenever the key is saved.
    func configure(id: UUID, url: String, sync: String) {
        let sig = url + "|" + sync
        guard sig != self.sig else { return }
        self.sig = sig; self.id = id; custom = !url.isEmpty; self.url = custom ? url : Self.defaultSite; remote = []; failed = false
        Task { await fetch() }
    }
    private var id: UUID?, custom = false
    func start() { poll(self, every: 900) { m in Task { await m.fetch() } } }

    private func fetch() async {
        let key = id.flatMap { Keychain.get($0.uuidString) } ?? ""
        guard !key.isEmpty || custom else { return } // nothing to sync until a key is saved or a URL is set
        guard var u = Self.allowed(url) else { failed = true; return }
        if !key.isEmpty { u = URL(string: "/api/data", relativeTo: u)?.absoluteURL ?? u }
        do {
            var req = URLRequest(url: u); req.cachePolicy = .reloadIgnoringLocalCacheData; req.timeoutInterval = 15
            if !key.isEmpty { req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
            let (d, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            remote = key.isEmpty ? try Self.parse(d) : try Self.parseSite(d); failed = false
        } catch { failed = true }
    }

    /// Days where the account's daily goal was met (at least `goalN` habits done), from the site's `/api/data` JSON.
    /// shortcut: the site's "xp" goal mode is treated as "at least one habit done"; match it exactly if you use that mode.
    static func parseSite(_ d: Data) throws -> Set<String> {
        guard let root = try JSONSerialization.jsonObject(with: d) as? [String: Any], let data = root["data"] as? [String: Any] else { throw URLError(.cannotParseResponse) }
        func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        let settings = data["settings"] as? [String: Any]
        let need = settings?["goalMode"] as? String == "xp" ? 1 : max(1, Int(num(settings?["goalN"]) ?? 1))
        let logs = data["logs"] as? [String: Any] ?? [:]
        var count: [String: Int] = [:]
        for h in data["habits"] as? [[String: Any]] ?? [] {
            guard let hid = h["id"] as? String, let days = logs[hid] as? [String: Any] else { continue }
            let perDay = max(1, num((h["sched"] as? [String: Any])?["perDay"]) ?? 1), target = num(h["target"]) ?? 0
            for (day, e) in days {
                guard let e = e as? [String: Any] else { continue }
                let v = num(e["v"]) ?? 0, flag = e["done"] as? Bool == true
                let done: Bool
                switch h["type"] as? String {
                case "check": done = v >= perDay
                case "duration", "quantity": done = target > 0 ? v >= target : v > 0
                case "milestone": done = flag
                case "avoid": done = h["avoidStyle"] as? String == "limit" ? (e["v"] is NSNumber && v <= (num(h["limit"]) ?? 0)) : flag
                default: done = false
                }
                if done { count[day, default: 0] += 1 }
            }
        }
        return Set(count.filter { $0.value >= need && $0.key.count >= 10 }.keys.map { String($0.prefix(10)) })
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

// MARK: Volume and brightness

@MainActor final class VolumeModel: ObservableObject {
    @Published var level = 0.0
    @Published var muted = false
    @Published var available = true

    func start() { read(); poll(self, every: 1) { $0.read() } }

    private func device() -> AudioDeviceID? {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }
    private func addr(_ sel: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }
    private static let volumeSelector: AudioObjectPropertySelector = 0x766D7663 // 'vmvc': the volume the system's own slider uses

    func read() {
        guard let d = device() else { available = false; return }
        var v = Float32(0), size = UInt32(4), a = addr(Self.volumeSelector)
        if AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr { level = Double(v); available = true } else { available = false; return }
        var m = UInt32(0); a = addr(kAudioDevicePropertyMute); size = 4
        muted = AudioObjectGetPropertyData(d, &a, 0, nil, &size, &m) == noErr && m != 0
    }
    func set(_ v: Double) {
        guard let d = device() else { return }
        var f = Float32(min(1, max(0, v))), a = addr(Self.volumeSelector)
        if AudioObjectSetPropertyData(d, &a, 0, nil, 4, &f) == noErr { level = Double(f); if muted && f > 0 { setMute(false) } }
    }
    func toggleMute() { setMute(!muted) }
    private func setMute(_ on: Bool) {
        guard let d = device() else { return }
        var m = UInt32(on ? 1 : 0), a = addr(kAudioDevicePropertyMute)
        if AudioObjectSetPropertyData(d, &a, 0, nil, 4, &m) == noErr { muted = on }
    }
}

/// Built-in display brightness through the private DisplayServices framework (the only way on Apple Silicon). External monitors aren't supported.
enum DisplayBrightness {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static var builtin: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
    static func get() -> Double? {
        guard let lib, let sym = dlsym(lib, "DisplayServicesGetBrightness"), let d = builtin else { return nil }
        var v: Float = 0
        return unsafeBitCast(sym, to: Get.self)(d, &v) == 0 ? Double(v) : nil
    }
    static func set(_ v: Double) {
        guard let lib, let sym = dlsym(lib, "DisplayServicesSetBrightness"), let d = builtin else { return }
        _ = unsafeBitCast(sym, to: Set.self)(d, Float(min(1, max(0, v))))
    }
}

@MainActor final class BrightnessModel: ObservableObject {
    @Published var level = 0.5
    func start() { read(); poll(self, every: 1) { $0.read() } }
    private func read() { if let v = DisplayBrightness.get() { level = v } }
    func set(_ v: Double) { DisplayBrightness.set(v); level = min(1, max(0, v)) }
}
