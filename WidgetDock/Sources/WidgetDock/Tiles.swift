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
                ForEach(shown) { item in view(for: item.kind) }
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

    @ViewBuilder private func view(for kind: WidgetKind) -> some View {
        switch kind {
        case .clock: ClockTile()
        case .weather: WeatherTile()
        case .apps: AppsTile()
        case .cpu: CPUTile()
        case .memory: MemoryTile()
        case .battery: BatteryTile()
        case .nowPlaying: NowPlayingTile()
        case .dayProgress: DayProgressTile()
        case .monthDots: MonthDotsTile()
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
    @StateObject private var model = WeatherModel()
    @ObservedObject var settings = Settings.shared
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
        .onAppear { model.start() }
        .onChange(of: settings.weatherCity) { model.reload() }
        .onChange(of: settings.units) { model.reload() }
    }
}

struct AppsTile: View {
    @StateObject private var model = AppsModel()
    @ObservedObject var settings = Settings.shared
    var body: some View {
        let cols = [GridItem(.fixed(22), spacing: 6), GridItem(.fixed(22), spacing: 6)]
        LazyVGrid(columns: cols, spacing: 5) {
            ForEach(settings.pinnedApps, id: \.self) { id in
                Button { model.open(id) } label: {
                    Group {
                        if let img = model.icon(id) { Image(nsImage: img).resizable() } else { Color.gray.opacity(0.3) }
                    }
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .bottom) {
                        if model.running.contains(id) { Circle().fill(.primary).frame(width: 3, height: 3).shadow(color: .white.opacity(0.8), radius: 2).offset(y: 3) }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .tile(width: 62)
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

struct CPUTile: View {
    @StateObject private var model = CPUModel()
    var body: some View {
        Ring(fraction: Double(model.usage) / 100, color: .orange, text: "\(model.usage)", symbol: "cpu")
            .tile(width: 56).onAppear { model.start() }
    }
}

struct MemoryTile: View {
    @StateObject private var model = MemoryModel()
    var body: some View {
        Ring(fraction: Double(model.percent) / 100, color: .pink, text: "\(model.percent)", symbol: "memorychip")
            .tile(width: 56).onAppear { model.start() }
    }
}

struct BatteryTile: View {
    @StateObject private var model = BatteryModel()
    var body: some View {
        Ring(fraction: Double(model.percent) / 100, color: model.percent < 20 ? .red : .mint,
             text: "\(model.percent)", symbol: model.charging ? "bolt.fill" : nil)
            .tile(width: 56).onAppear { model.start() }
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

struct MonthDotsTile: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 3600)) { ctx in
            let cal = Calendar.current
            let total = cal.range(of: .day, in: .month, for: ctx.date)?.count ?? 30
            let day = cal.component(.day, from: ctx.date)
            VStack(alignment: .leading, spacing: 4) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(5), spacing: 2), count: 11), spacing: 2) {
                    ForEach(1...total, id: \.self) { i in
                        Circle().fill(i <= day ? settings.accent(.mint) : Color.primary.opacity(0.18)).frame(width: 5, height: 5)
                            .shadow(color: i <= day ? settings.accent(.mint).opacity(0.7) : .clear, radius: 2)
                    }
                }
                HStack {
                    Text(ctx.date.formatted(.dateTime.month(.abbreviated).year())).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(day * 100 / total)%").fontWeight(.semibold)
                }
                .font(.system(size: 9))
            }
            .padding(.horizontal, 10)
        }
        .tile(width: 110)
    }
}

struct NowPlayingTile: View {
    @StateObject private var model = NowPlayingModel()
    var body: some View {
        HStack(spacing: 8) {
            art
            if let t = model.track {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    Text(t.artist).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    ProgressView(value: t.duration > 0 ? min(1, t.position / t.duration) : 0).progressViewStyle(.linear).tint(.primary)
                        .scaleEffect(y: 0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    control("backward.fill", 11, "Previous track") { model.send("previous track") }
                    control(t.playing ? "pause.fill" : "play.fill", 14, t.playing ? "Pause" : "Play") { model.send("playpause") }
                    control("forward.fill", 11, "Next track") { model.send("next track") }
                }
            } else {
                Text("Not playing").font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 8)
        .tile(width: 260)
        .onAppear { model.start() }
    }

    private var art: some View {
        Group {
            if let url = model.track?.artURL {
                AsyncImage(url: url) { $0.resizable() } placeholder: { Color.gray.opacity(0.3) }
            } else {
                Image(systemName: "music.note").font(.system(size: 16)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.primary.opacity(0.06))
            }
        }
        .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func control(_ symbol: String, _ size: CGFloat, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: size)).frame(width: 22, height: 26) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}
