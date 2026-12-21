import SwiftUI

// Look: frosted glass plate with a warm-to-cool tint and a bright edge, glossy tiles, glowing gradient rings,
// rounded numerals, one accent color per widget.

struct TileStyle: ViewModifier {
    let width: CGFloat
    @ObservedObject var settings = Settings.shared
    @Environment(\.colorScheme) var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let dark = scheme == .dark
        let on = settings.tileBackgrounds
        content.frame(width: width, height: 56)
            .background(shape.fill(LinearGradient(colors: [.white.opacity(on ? (dark ? 0.16 : 0.6) * settings.preset.gloss : 0), .white.opacity(on ? (dark ? 0.04 : 0.2) * settings.preset.gloss : 0)],
                                                  startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(on ? (dark ? 0.32 : 0.9) * settings.preset.gloss : 0), .white.opacity(on ? 0.03 : 0)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}
extension View { func tile(width: CGFloat) -> some View { modifier(TileStyle(width: width)) } }

let barMargin: CGFloat = 14

/// The bar is laid out at full size and scaled visually; the panel multiplies `fittingSize` by `scale` to match (see AppDelegate.fit).
struct BarView: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        BarContent().padding(barMargin).fixedSize()
            .modifier(ForcedTone(tone: settings.tone))
            .scaleEffect(settings.scale, anchor: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ForcedTone: ViewModifier {
    let tone: Tone
    @ViewBuilder func body(content: Content) -> some View {
        switch tone {
        case .auto: content
        case .dark: content.environment(\.colorScheme, .dark)
        case .light: content.environment(\.colorScheme, .light)
        }
    }
}

struct BarContent: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var settings = Settings.shared
    @Environment(\.colorScheme) var scheme
    private var dark: Bool { scheme == .dark }

    /// Frosted glass with a warm (top left) to cool (bottom right) tint and a bright, fading edge.
    private func glass<S: InsettableShape>(_ shape: S) -> some View {
        let p = settings.preset, k = p.strength * (dark ? 1 : 0.6), t = p.tint
        return ZStack {
            if p.frosted {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.black.opacity(dark ? p.base : 0))
                shape.fill(LinearGradient(colors: [t[0].opacity(0.34 * k), t[1].opacity(0.14 * k), t[2].opacity(0.30 * k)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                shape.fill(dark ? Color(white: 0.09) : Color(white: 0.97))
            }
        }
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.45 : 0.9), .white.opacity(0.05), .white.opacity(dark ? 0.18 : 0.4)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
    }

    var body: some View {
        VStack(spacing: 6) {
            if store.profiles.count > 1 { tabs }
            HStack(spacing: settings.spacing) {
                let shown = store.active.items.filter { $0.kind.available }
                if shown.isEmpty {
                    Button { Browser.show() } label: {
                        Label("Add widgets", systemImage: "plus").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).tile(width: 140)
                }
                ForEach(shown) { item in view(for: item).editable(item.id) }
            }
            .padding(6)
            .background(glass(RoundedRectangle(cornerRadius: 24, style: .continuous)))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3) // stays inside the panel's 14pt margin, or it clips
        }
        .fontDesign(.rounded)
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(store.profiles) { p in
                let on = p.id == store.activeID
                Button { store.activeID = p.id } label: {
                    Text(p.name).font(.system(size: 10, weight: .medium)).lineLimit(1).padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Capsule().fill(on ? Color.primary.opacity(0.18) : .clear))
                        .foregroundStyle(on ? .primary : .secondary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(glass(Capsule()))
    }

    @ViewBuilder private func view(for item: Item) -> some View {
        switch item.kind {
        case .clock: ClockTile()
        case .weather: WeatherTile(item: item)
        case .apps: AppsTile(item: item)
        case .stats, .cpu, .memory, .battery: StatsTile(item: item)
        case .nowPlaying: NowPlayingTile()
        case .dayProgress: DayProgressTile()
        case .monthDots: HabitTile(item: item)
        case .claude: ClaudeTile(item: item)
        case .volume: VolumeTile()
        case .brightness: BrightnessTile()
        }
    }
}

struct ClockTile: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(spacing: 1) {
                Text(ctx.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 24, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
        }
        .tile(width: 92)
    }
}

struct WeatherTile: View {
    let item: Item
    @StateObject private var model = WeatherModel()
    @ObservedObject var settings = Settings.shared
    private var city: String { item.config["city"] ?? settings.weatherCity }
    private var source: WeatherSource { WeatherSource(rawValue: item.config["source"] ?? "") ?? .openMeteo }
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.temp).font(.system(size: 24, weight: .bold))
                Text("Today").font(.system(size: 9)).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(model.days) { d in
                    VStack(spacing: 2) {
                        Text(d.label).font(.system(size: 8)).foregroundStyle(.secondary)
                        Image(systemName: d.symbol).symbolRenderingMode(settings.monochrome ? .monochrome : .multicolor).font(.system(size: 11))
                        Text("\(d.high)°").font(.system(size: 9, weight: .semibold))
                    }
                }
            }
        }
        .tile(width: 168)
        .onAppear { model.configure(city: city, source: source); model.start() }
        .onChange(of: city) { model.configure(city: city, source: source) }
        .onChange(of: source) { model.configure(city: city, source: source) }
        .onChange(of: settings.units) { model.reload() }
    }
}

struct AppsTile: View {
    let item: Item
    @StateObject private var model = AppsModel()
    @ObservedObject var settings = Settings.shared
    var body: some View {
        // One app is shown big, two side by side, three or four as a grid. Until edited, the widget uses the default apps from Settings.
        let ids = Array((item.config["apps"] != nil ? item.list("apps") : settings.pinnedApps).prefix(Settings.maxPins))
        let size: CGFloat = ids.count == 1 ? 36 : ids.count == 2 ? 30 : 22
        let cols = Array(repeating: GridItem(.fixed(size), spacing: ids.count == 2 ? 10 : 6), count: ids.count <= 2 ? max(1, ids.count) : 2)
        LazyVGrid(columns: cols, spacing: 5) {
            ForEach(ids, id: \.self) { id in
                Button { model.open(id) } label: {
                    Group {
                        if let img = model.icon(id) { Image(nsImage: img).resizable() } else { Color.gray.opacity(0.3) }
                    }
                    .frame(width: size, height: size)
                    .overlay(alignment: .bottom) {
                        if model.running.contains(id) { Circle().fill(.primary).frame(width: 3, height: 3).shadow(color: .white.opacity(0.8), radius: 2).offset(y: 3) }
                    }
                }
                .buttonStyle(.plain).accessibilityLabel(model.name(id))
            }
        }
        .tile(width: ids.count == 1 ? 56 : ids.count == 2 ? 88 : 62)
    }
}

struct Ring: View {
    let fraction: Double, color: Color, text: String, symbol: String?
    @ObservedObject var settings = Settings.shared
    var body: some View {
        let c = settings.accent(color)
        ZStack {
            Circle().stroke(c.opacity(0.2), lineWidth: 5)
            Circle().trim(from: 0, to: max(0.02, min(1, fraction)))
                .stroke(LinearGradient(colors: [c.opacity(0.55), c], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                .shadow(color: c.opacity(0.6), radius: 4)
            VStack(spacing: 0) {
                if let symbol { Image(systemName: symbol).font(.system(size: 7, weight: .bold)).foregroundStyle(c) }
                Text(text).font(.system(size: 13, weight: .bold))
            }
        }
        .frame(width: 40, height: 40)
    }
}

enum Metric: String, CaseIterable, Identifiable {
    case cpu, ram, memory, disk, battery, wifi
    var id: String { rawValue }
    var title: String { ["cpu": "CPU", "ram": "RAM usage", "memory": "Memory used (GB)", "disk": "Disk used", "battery": "Battery", "wifi": "Wi-Fi signal"][rawValue]! }
    var symbol: String { ["cpu": "cpu", "ram": "memorychip", "memory": "memorychip.fill", "disk": "internaldrive", "battery": "battery.100", "wifi": "wifi"][rawValue]! }
    var available: Bool { self == .battery ? Battery.read() != nil : true }
}

/// Several system readings in one widget; right-click to choose which.
struct StatsTile: View {
    let item: Item
    var body: some View {
        let chosen = Set(item.list("metrics"))
        let metrics = Metric.allCases.filter { chosen.contains($0.rawValue) && $0.available }
        let shown = metrics.isEmpty ? [Metric.cpu] : metrics
        HStack(spacing: 6) { ForEach(shown) { MetricRing(metric: $0) } }
            .tile(width: CGFloat(shown.count) * 46 + 10)
    }
}

struct MetricRing: View {
    let metric: Metric
    var body: some View {
        switch metric {
        case .cpu: CPURing()
        case .ram: RAMRing(gb: false)
        case .memory: RAMRing(gb: true)
        case .disk: DiskRing()
        case .battery: BatteryRing()
        case .wifi: WifiRing()
        }
    }
}

struct CPURing: View {
    @StateObject private var model = CPUModel()
    var body: some View { Ring(fraction: Double(model.usage) / 100, color: .orange, text: "\(model.usage)", symbol: "cpu").onAppear { model.start() } }
}
struct RAMRing: View {
    let gb: Bool
    @StateObject private var model = MemoryModel()
    var body: some View {
        Ring(fraction: Double(model.percent) / 100, color: gb ? .purple : .pink,
             text: gb ? String(format: "%.0f", model.usedGB) : "\(model.percent)", symbol: "memorychip")
            .onAppear { model.start() }
            .accessibilityLabel(gb ? String(format: "Memory used %.1f of %.0f gigabytes", model.usedGB, model.totalGB) : "RAM usage \(model.percent) percent")
    }
}
struct DiskRing: View {
    @StateObject private var model = DiskModel()
    var body: some View { Ring(fraction: Double(model.percent) / 100, color: .blue, text: "\(model.percent)", symbol: "internaldrive").onAppear { model.start() } }
}
struct BatteryRing: View {
    @StateObject private var model = BatteryModel()
    var body: some View {
        Ring(fraction: Double(model.percent) / 100, color: model.percent < 20 ? .red : .mint, text: "\(model.percent)", symbol: model.charging ? "bolt.fill" : "battery.100")
            .onAppear { model.start() }
    }
}
struct WifiRing: View {
    @StateObject private var model = WifiModel()
    var body: some View {
        Ring(fraction: model.quality, color: .cyan, text: model.connected ? "\(Int(model.quality * 100))" : "–", symbol: model.connected ? "wifi" : "wifi.slash")
            .onAppear { model.start() }
            .accessibilityLabel(model.connected ? "Wi-Fi signal \(Int(model.quality * 100)) percent, \(model.mbps) megabits per second" : "Wi-Fi off")
    }
}

struct DayProgressTile: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let f = ctx.date.timeIntervalSince(Calendar.current.startOfDay(for: ctx.date)) / 86400
            Ring(fraction: f, color: .yellow, text: "\(Int(f * 100))", symbol: "sun.max.fill")
        }
        .tile(width: 56)
    }
}

func dayKey(_ y: Int, _ m: Int, _ d: Int) -> String { String(format: "%04d-%02d-%02d", y, m, d) }
func dayKey(_ date: Date, _ cal: Calendar = .current) -> String {
    let c = cal.dateComponents([.year, .month, .day], from: date); return dayKey(c.year!, c.month!, c.day!)
}
/// Consecutive done days ending today (or yesterday, if today isn't done yet).
func streak(_ done: Set<String>, today: Date, _ cal: Calendar = .current) -> Int {
    var n = 0, d = today
    if !done.contains(dayKey(d, cal)) { d = cal.date(byAdding: .day, value: -1, to: d)! }
    while done.contains(dayKey(d, cal)), n < 400 { n += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
    return n
}

/// Habit tracker: tap a dot (or the big circle for today) to mark a day. Optionally also reads days from a URL on your website.
struct HabitTile: View {
    let item: Item
    @StateObject private var model = HabitModel()
    @ObservedObject var settings = Settings.shared
    private func sync() { model.configure(id: item.id, url: item.config["url"] ?? "", sync: item.config["sync"] ?? "") }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 3600)) { ctx in
            let cal = Calendar.current, now = ctx.date
            let c = cal.dateComponents([.year, .month, .day], from: now)
            let total = cal.range(of: .day, in: .month, for: now)?.count ?? 30, today = c.day!
            let done = Set(item.list("done")).union(model.remote)
            let key = { (d: Int) in dayKey(c.year!, c.month!, d) }
            let doneToday = done.contains(key(today))
            let accent = settings.accent(.mint)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(item.config["name"].flatMap { $0.isEmpty ? nil : $0 } ?? "Habit").font(.system(size: 10, weight: .semibold)).lineLimit(1)
                        if item.config["url"]?.isEmpty == false || item.config["sync"]?.isEmpty == false {
                            Image(systemName: model.failed ? "exclamationmark.triangle.fill" : "arrow.triangle.2.circlepath").font(.system(size: 8))
                                .foregroundStyle(model.failed ? .orange : .secondary).accessibilityLabel(model.failed ? "Sync failed: check the key and address" : "Synced with your website")
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(6), spacing: 2), count: 16), spacing: 2) {
                        ForEach(1...total, id: \.self) { i in
                            Button { Store.shared.toggleDay(item.id, key(i)) } label: {
                                Circle().fill(done.contains(key(i)) ? accent : Color.primary.opacity(i > today ? 0.08 : 0.2)).frame(width: 6, height: 6)
                                    .shadow(color: done.contains(key(i)) ? accent.opacity(0.7) : .clear, radius: 2).contentShape(Rectangle().inset(by: -1))
                            }
                            .buttonStyle(.plain).disabled(i > today)
                            .accessibilityLabel("Day \(i)").accessibilityValue(done.contains(key(i)) ? "done" : "not done")
                        }
                    }
                    Text("\(streak(done, today: now))-day streak").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                Button { Store.shared.toggleDay(item.id, key(today)) } label: {
                    Image(systemName: doneToday ? "checkmark.circle.fill" : "circle").font(.system(size: 26, weight: .light))
                        .foregroundStyle(doneToday ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                        .shadow(color: doneToday ? accent.opacity(0.6) : .clear, radius: 4)
                }
                .buttonStyle(.plain).accessibilityLabel("Mark today").accessibilityValue(doneToday ? "done" : "not done")
            }
            .padding(.horizontal, 10)
        }
        .tile(width: 200)
        .onAppear { sync(); model.start() }
        .onChange(of: item.config["url"]) { sync() }
        .onChange(of: item.config["sync"]) { sync() }
    }
}

/// Eight-ray burst for the Claude widget (a generic asterisk, not the official logo).
struct Burst: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            p.move(to: CGPoint(x: c.x + cos(a) * R * 0.28, y: c.y + sin(a) * R * 0.28))
            p.addLine(to: CGPoint(x: c.x + cos(a) * R, y: c.y + sin(a) * R))
        }
        return p
    }
}

/// Claude usage: thick ring = current 5-hour session, thin outer ring = this week, against limits you set (right-click).
struct ClaudeTile: View {
    let item: Item
    @ObservedObject var usage = ClaudeUsage.shared
    private let gold = Color(red: 0.86, green: 0.68, blue: 0.27)
    private func limit(_ key: String, _ def: Double) -> Double { max(0.1, Double(item.config[key] ?? "") ?? def) * 1_000_000 }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let n = usage.numbers, live = usage.live
            let f5 = live?.five ?? min(1, Double(n.sessionTokens) / limit("limit5", 5)), fw = live?.week ?? min(1, Double(n.weekTokens) / limit("limitWeek", 40))
            let reset = live != nil ? live?.fiveReset : n.sessionEnds
            let hot = f5 >= 0.85 ? Theme.coral : gold
            HStack(spacing: 9) {
                ZStack {
                    Circle().stroke(gold.opacity(0.15), lineWidth: 2.5)
                    Circle().trim(from: 0, to: max(0.01, fw)).stroke(gold.opacity(0.6), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                    Circle().inset(by: 5).stroke(hot.opacity(0.2), lineWidth: 5)
                    Circle().inset(by: 5).trim(from: 0, to: max(0.01, f5)).stroke(hot, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90)).shadow(color: hot.opacity(0.55), radius: 3)
                    Burst().stroke(.primary.opacity(0.85), style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(width: 14, height: 14)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(n.hasData || live != nil ? "\(Int(f5 * 100))%" : "–").font(.system(size: 21, weight: .bold))
                    Text(reset.map { "resets in " + remaining($0, from: ctx.date) } ?? (n.hasData || live != nil ? "no active session" : "no Claude Code data"))
                        .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    Text("week \(Int(fw * 100))%").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Claude usage: session \(Int(f5 * 100)) percent, week \(Int(fw * 100)) percent")
        }
        .tile(width: 146)
        .onAppear { usage.start() }
    }
    private func remaining(_ end: Date, from now: Date) -> String {
        let m = max(0, Int(end.timeIntervalSince(now) / 60)); return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}

struct NowPlayingTile: View {
    @StateObject private var model = NowPlayingModel()
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 8) {
                art
                if let t = model.track {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title.isEmpty ? t.app : t.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        Text(t.artist.isEmpty || t.title.isEmpty ? t.app : "\(t.artist) · \(t.app)").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        ProgressView(value: t.duration > 0 ? t.position(at: ctx.date) / t.duration : 0).progressViewStyle(.linear).tint(.primary)
                            .scaleEffect(y: 0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 0) {
                        control("backward.fill", 11, "Previous track") { model.send("prev") }
                        control("gobackward.10", 14, "Back 10 seconds") { model.send("skip -10") }
                        control(t.playing ? "pause.fill" : "play.fill", 16, t.playing ? "Pause" : "Play") { model.send("toggle") }
                        control("goforward.10", 14, "Forward 10 seconds") { model.send("skip 10") }
                        control("forward.fill", 11, "Next track") { model.send("next") }
                    }
                } else {
                    Text(model.unavailable ? "Now Playing isn't available" : "Not playing").font(.system(size: 11)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 8)
        .tile(width: 350)
        .onAppear { model.start() }
    }

    private var art: some View {
        Group {
            if let img = model.track?.art {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: 16)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.primary.opacity(0.06))
            }
        }
        .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func control(_ symbol: String, _ size: CGFloat, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: size)).frame(width: 24, height: 28).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Icon + slider + number, shared by the volume and brightness widgets.
struct LevelTile: View {
    let symbol: String, label: String
    @Binding var level: Double
    var iconAction: (() -> Void)?
    var body: some View {
        HStack(spacing: 8) {
            Button { iconAction?() } label: { Image(systemName: symbol).font(.system(size: 15)).frame(width: 24, height: 28).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(iconAction == nil ? label : "Mute")
            ThemedSlider(label: label, value: $level, range: 0...1, focusRing: false).frame(width: 96)
            Text("\(Int((level * 100).rounded()))").font(.system(size: 13, weight: .bold)).frame(width: 28, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .tile(width: 192)
    }
}

struct VolumeTile: View {
    @StateObject private var model = VolumeModel()
    var body: some View {
        let symbol = model.muted || model.level == 0 ? "speaker.slash.fill" : model.level < 0.34 ? "speaker.wave.1.fill" : model.level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        Group {
            if model.available {
                LevelTile(symbol: symbol, label: "Volume", level: Binding(get: { model.muted ? 0 : model.level }, set: { model.set($0) }), iconAction: model.toggleMute)
            } else {
                Text("No volume control for this output").font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 8).tile(width: 192)
            }
        }
        .onAppear { model.start() }
    }
}

struct BrightnessTile: View {
    @StateObject private var model = BrightnessModel()
    var body: some View {
        LevelTile(symbol: model.level < 0.4 ? "sun.min.fill" : "sun.max.fill", label: "Brightness", level: Binding(get: { model.level }, set: { model.set($0) }))
            .onAppear { model.start() }
    }
}
