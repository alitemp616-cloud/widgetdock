import AppKit
import EventKit
import SwiftUI

// What lives inside the open notch: timer, file shelf, clipboard history, calendar and its own widgets.

// MARK: Timer

/// "4:05", or "1:00:00" from an hour up. Rounds up, so it reads 0:00 only when it is really over.
func countdown(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

@MainActor final class NotchTimer: ObservableObject {
    static let shared = NotchTimer()
    @Published private(set) var end: Date?
    @Published private(set) var paused: TimeInterval?
    var active: Bool { end != nil || paused != nil }

    func remaining(at now: Date = Date()) -> TimeInterval { paused ?? max(0, end?.timeIntervalSince(now) ?? 0) }
    func start(minutes: Int, at now: Date = Date()) { paused = nil; end = now.addingTimeInterval(Double(minutes) * 60) }
    func addMinute() { if let p = paused { paused = p + 60 } else if let e = end { end = e.addingTimeInterval(60) } }
    func togglePause(at now: Date = Date()) {
        if let p = paused { end = now.addingTimeInterval(p); paused = nil }
        else if end != nil { paused = remaining(at: now); end = nil }
    }
    func cancel() { end = nil; paused = nil }
    /// True exactly once, when a running timer runs out.
    func finish(at now: Date = Date()) -> Bool {
        guard let e = end, now >= e else { return false }
        end = nil; return true
    }
}

struct TimerTab: View {
    @ObservedObject var timer = NotchTimer.shared
    var body: some View {
        if timer.active {
            HStack(spacing: 14) {
                TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                    Text(countdown(timer.remaining(at: ctx.date))).font(.system(size: 36, weight: .bold)).monospacedDigit()
                }
                GlowButton(title: timer.paused == nil ? "Pause" : "Resume", symbol: timer.paused == nil ? "pause.fill" : "play.fill", prominent: true) { timer.togglePause() }
                GlowButton(title: "1 min", symbol: "plus") { timer.addMinute() }
                GlowButton(title: "Cancel", symbol: "xmark", destructive: true) { timer.cancel() }
            }
        } else {
            VStack(spacing: 10) {
                Text("Start a timer").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                HStack(spacing: 8) { ForEach([1, 5, 10, 15, 25, 45], id: \.self) { m in GlowButton(title: "\(m) min") { timer.start(minutes: m) } } }
            }
        }
    }
}

// MARK: File shelf

/// Files parked on the notch. Only their locations are remembered; the files stay where they are.
@MainActor final class Shelf: ObservableObject {
    static let shared = Shelf()
    static let limit = 12
    @Published private(set) var files: [URL]
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        files = (defaults.stringArray(forKey: "shelf") ?? []).map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
    func add(_ urls: [URL]) {
        for u in urls where u.isFileURL && !files.contains(u) { files.append(u) }
        files = Array(files.suffix(Self.limit)); save()
    }
    func remove(_ url: URL) { files.removeAll { $0 == url }; save() }
    func clear() { files = []; save() }
    /// Forget files that have since been moved or deleted.
    func prune() { let kept = files.filter { FileManager.default.fileExists(atPath: $0.path) }; if kept != files { files = kept; save() } }
    private func save() { defaults.set(files.map(\.path), forKey: "shelf") }
}

struct ShelfTab: View {
    @ObservedObject var shelf = Shelf.shared
    var body: some View {
        Group {
            if shelf.files.isEmpty {
                Label("Drag files onto the notch to park them here", systemImage: "tray.and.arrow.down").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) { ForEach(shelf.files, id: \.self) { file($0) } }.padding(.vertical, 4)
                    }
                    IconButton(symbol: "trash", label: "Clear the shelf") { shelf.clear() }
                }
            }
        }
        .onAppear { shelf.prune() }
    }
    private func file(_ url: URL) -> some View {
        Button { NSWorkspace.shared.open(url) } label: {
            VStack(spacing: 3) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 44, height: 44)
                Text(url.lastPathComponent).font(.system(size: 9)).lineLimit(1).truncationMode(.middle).frame(width: 66)
            }
        }
        .buttonStyle(.plain)
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .overlay(alignment: .topTrailing) {
            Button { shelf.remove(url) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(.white, .black.opacity(0.7)) }
                .buttonStyle(.plain).accessibilityLabel("Remove \(url.lastPathComponent) from the shelf")
        }
        .help(url.path)
    }
}

// MARK: Clipboard history

struct Clip: Identifiable {
    let id = UUID()
    /// Every type of every pasteboard item, so copying it back restores exactly what was copied.
    let items: [[String: Data]]
    var text: String? { items.first?[NSPasteboard.PasteboardType.string.rawValue].flatMap { String(data: $0, encoding: .utf8) } }
    var files: [URL] { items.compactMap { $0[NSPasteboard.PasteboardType.fileURL.rawValue].flatMap { String(data: $0, encoding: .utf8) }.flatMap(URL.init(string:)) } }
    var image: NSImage? { [NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.tiff.rawValue].lazy.compactMap { items.first?[$0] }.first.flatMap(NSImage.init(data:)) }
    var label: String {
        if !files.isEmpty { return files.map(\.lastPathComponent).joined(separator: ", ") }
        if let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return String(t.prefix(200)).replacingOccurrences(of: "\n", with: " ") }
        return image != nil ? "Image" : "Copied item"
    }
    func same(as other: Clip) -> Bool { if files.isEmpty, let a = text, let b = other.text { return a == b }; return items == other.items }
}

/// Remembers what you copy, in memory only: nothing is written to disk and it is gone when the app quits.
@MainActor final class Clipboard: ObservableObject {
    static let shared = Clipboard()
    static let limit = 20, maxBytes = 8_000_000
    @Published private(set) var clips: [Clip] = []
    private let board: NSPasteboard
    private var count = 0
    private var timer: Timer?
    init(board: NSPasteboard = .general) { self.board = board }

    /// Password managers and apps that copy something just in passing mark it with these; we never keep those.
    static func isPrivate(_ types: [String]) -> Bool {
        !Set(types).isDisjoint(with: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"])
    }

    func apply(enabled: Bool) {
        timer?.invalidate(); timer = nil
        guard enabled else { clips = []; return }
        record()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self, self.board.changeCount != self.count { self.record() } }
        }
    }

    func record() {
        count = board.changeCount
        guard !Self.isPrivate(board.types?.map(\.rawValue) ?? []) else { return }
        let items = (board.pasteboardItems ?? []).map { item in
            Dictionary(item.types.compactMap { t in item.data(forType: t).map { (t.rawValue, $0) } }, uniquingKeysWith: { a, _ in a })
        }.filter { !$0.isEmpty }
        guard !items.isEmpty, items.reduce(0, { $0 + $1.values.reduce(0) { $0 + $1.count } }) <= Self.maxBytes else { return }
        add(Clip(items: items))
    }

    private func add(_ clip: Clip) {
        clips.removeAll { $0.same(as: clip) }
        clips.insert(clip, at: 0)
        clips = Array(clips.prefix(Self.limit))
    }

    /// Puts an older copy back on the clipboard, ready to paste.
    func copy(_ clip: Clip) {
        board.clearContents()
        board.writeObjects(clip.items.map { types in
            let item = NSPasteboardItem()
            for (t, d) in types { item.setData(d, forType: NSPasteboard.PasteboardType(t)) }
            return item
        })
        count = board.changeCount
        add(clip)
    }
    func clear() { clips = [] }
}

struct ClipboardTab: View {
    @ObservedObject var clipboard = Clipboard.shared
    @ObservedObject var settings = Settings.shared
    @State private var copied: UUID?
    var body: some View {
        if clipboard.clips.isEmpty {
            Label(settings.clipboardHistory ? "Copy something and it shows up here" : "Clipboard history is off in Settings", systemImage: "doc.on.clipboard")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        } else {
            HStack(alignment: .top, spacing: 8) {
                ScrollView {
                    VStack(spacing: 3) { ForEach(clipboard.clips) { row($0) } }
                }
                IconButton(symbol: "trash", label: "Clear clipboard history") { clipboard.clear() }
            }
        }
    }
    private func row(_ clip: Clip) -> some View {
        Button {
            clipboard.copy(clip)
            copied = clipboard.clips.first?.id
        } label: {
            HStack(spacing: 8) {
                Group {
                    if let i = clip.files.first { Image(nsImage: NSWorkspace.shared.icon(forFile: i.path)).resizable() }
                    else if clip.text == nil, let img = clip.image { Image(nsImage: img).resizable().scaledToFill() }
                    else { Image(systemName: "text.alignleft").foregroundStyle(.secondary) }
                }
                .frame(width: 18, height: 18).clipped()
                Text(clip.label).font(.system(size: 11)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: copied == clip.id ? "checkmark" : "doc.on.doc").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).frame(height: 22).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Copy again: \(clip.label)")
    }
}

// MARK: Calendar

@MainActor final class CalendarModel: ObservableObject {
    static let shared = CalendarModel()
    struct Event: Identifiable { let id = UUID(); let title, when: String }
    @Published var events: [Event] = []
    @Published var access = EKEventStore.authorizationStatus(for: .event)
    private let store = EKEventStore()
    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }
    func refresh() {
        access = EKEventStore.authorizationStatus(for: .event)
        guard access == .fullAccess else { events = []; return }
        let now = Date(), cal = Calendar.current
        let found = store.events(matching: store.predicateForEvents(withStart: now, end: now.addingTimeInterval(2 * 86400), calendars: nil))
        events = found.filter { $0.endDate > now }.sorted { $0.startDate < $1.startDate }.prefix(3).map { e in
            let time = e.isAllDay ? "All day" : e.startDate.formatted(date: .omitted, time: .shortened)
            return Event(title: e.title ?? "Event", when: cal.isDateInToday(e.startDate) || e.startDate < now ? time : "Tomorrow, " + time)
        }
    }
    /// Asked only when you press the button, never on its own.
    func request() {
        NSApp.activate(ignoringOtherApps: true)
        Task { _ = try? await store.requestFullAccessToEvents(); refresh() }
    }
}

struct CalendarColumn: View {
    @ObservedObject var model = CalendarModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.system(size: 13, weight: .bold))
            switch model.access {
            case .fullAccess:
                if model.events.isEmpty { Text("Nothing coming up").font(.system(size: 10)).foregroundStyle(.secondary) }
                ForEach(model.events) { e in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(e.title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                        Text(e.when).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            case .notDetermined: GlowButton(title: "Show events", symbol: "calendar") { model.request() }
            default: Text("Calendar access is off. Turn it on in System Settings > Privacy & Security > Calendars.").font(.system(size: 9)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.refresh() }
    }
}

// MARK: Widgets

/// The notch's own widgets. It stays loaded while hidden, so opening the notch never shows half-loaded numbers.
struct NotchWidgets: View {
    let shown: Bool
    @ObservedObject var store = Store.shared
    var body: some View {
        let items = store.notchItems.filter { $0.kind.available }
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        WidgetView(item: item).overlay { if shown { RightClickCatcher { ItemEditor.show(item.id, from: $0) } } }
                    }
                    if items.isEmpty { GlowButton(title: "Add widgets", symbol: "plus") { Browser.show(notch: true) } }
                }
                .padding(.vertical, 6)
                .frame(minWidth: NotchView.openSize.width - 62) // centred until there are enough to scroll
            }
            IconButton(symbol: "plus", label: "Add widgets to the notch") { Browser.show(notch: true) }
        }
        .help("Right-click a widget to edit it")
    }
}
