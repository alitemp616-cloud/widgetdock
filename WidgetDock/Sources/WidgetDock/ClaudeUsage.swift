import Foundation

/// Claude usage from Claude Code's own local session logs (~/.claude/projects/**/*.jsonl). Nothing is sent anywhere.
/// Anthropic has no public API for plan limits, so this counts tokens (input + output + cache writes; cache reads are free)
/// and compares them with limits you set. It only sees Claude Code on this Mac, not claude.ai chats or other devices.
struct UsageEntry { let time: Date; let tokens: Int }

struct UsageNumbers: Equatable {
    var sessionTokens = 0          // current 5-hour block, 0 if none is active
    var sessionEnds: Date?
    var weekTokens = 0             // rolling 7 days
    var hasData = false
}

/// 5-hour blocks like Claude's session windows: a block starts at the first message (floored to the hour) and lasts 5 hours.
func summarize(_ entries: [UsageEntry], now: Date = Date()) -> UsageNumbers {
    let sorted = entries.sorted { $0.time < $1.time }
    var out = UsageNumbers(hasData: !sorted.isEmpty)
    out.weekTokens = sorted.filter { $0.time > now.addingTimeInterval(-7 * 86400) }.reduce(0) { $0 + $1.tokens }
    var start: Date?, total = 0
    for e in sorted {
        if let s = start, e.time < s.addingTimeInterval(5 * 3600) { total += e.tokens; continue }
        start = Date(timeIntervalSince1970: (e.time.timeIntervalSince1970 / 3600).rounded(.down) * 3600); total = e.tokens
    }
    if let s = start, now < s.addingTimeInterval(5 * 3600) { out.sessionTokens = total; out.sessionEnds = s.addingTimeInterval(5 * 3600) }
    return out
}

/// Pulls (timestamp, message id, tokens) out of one transcript line without a full JSON parse. nil if it has no usage.
func parseUsageLine(_ line: String) -> (key: String, entry: UsageEntry)? {
    func after(_ marker: String, in s: Substring) -> Substring? { s.range(of: marker).map { s[$0.upperBound...] } }
    func int(_ marker: String, in s: Substring) -> Int {
        guard let r = after(marker, in: s) else { return 0 }
        return Int(r.prefix { $0.isNumber }) ?? 0
    }
    let l = line[...]
    guard let usage = after("\"usage\":{", in: l), let ts = after("\"timestamp\":\"", in: l),
          let date = ISO8601DateFormatter.withFraction.date(from: String(ts.prefix { $0 != "\"" })) else { return nil }
    let msg = after("\"id\":\"msg_", in: l).map { String($0.prefix { $0 != "\"" }) } ?? ""
    let req = after("\"requestId\":\"", in: l).map { String($0.prefix { $0 != "\"" }) } ?? ""
    let tokens = int("\"input_tokens\":", in: usage) + int("\"output_tokens\":", in: usage) + int("\"cache_creation_input_tokens\":", in: usage)
    return (msg + "|" + req, UsageEntry(time: date, tokens: tokens))
}

extension ISO8601DateFormatter {
    nonisolated(unsafe) static let withFraction: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
}

/// Shared across all Claude widgets. Rescans every minute; each log file is read only from where it ended last time.
@MainActor final class ClaudeUsage: ObservableObject {
    static let shared = ClaudeUsage()
    @Published private(set) var numbers = UsageNumbers()
    private var started = false
    private let scanner = Scanner()

    func start() {
        guard !started else { return }
        started = true
        refresh()
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
    }

    private func refresh() {
        let scanner = scanner
        Task.detached(priority: .utility) {
            let n = summarize(scanner.scan())
            await MainActor.run { if ClaudeUsage.shared.numbers != n { ClaudeUsage.shared.numbers = n } }
        }
    }

    /// Touched only from one background task at a time (refresh runs every 60 s and a scan takes far less).
    private final class Scanner: @unchecked Sendable {
        private var offsets: [String: UInt64] = [:]
        private var entries: [String: UsageEntry] = [:]
        private let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")

        func scan() -> [UsageEntry] {
            let cutoff = Date().addingTimeInterval(-7 * 86400)
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])
            for case let url as URL in files ?? NSEnumerator() where url.pathExtension == "jsonl" {
                let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                guard let m = v?.contentModificationDate, m > cutoff, let size = v?.fileSize else { continue }
                read(url, size: UInt64(size))
            }
            entries = entries.filter { $0.value.time > cutoff }
            return Array(entries.values)
        }

        private func read(_ url: URL, size: UInt64) {
            var from = offsets[url.path] ?? 0
            if size < from { from = 0 }          // file was replaced
            guard size > from, let h = try? FileHandle(forReadingFrom: url) else { return }
            defer { try? h.close() }
            try? h.seek(toOffset: from)
            var carry = Data()
            while let chunk = try? h.read(upToCount: 8 << 20), !chunk.isEmpty {
                carry.append(chunk)
                guard let nl = carry.lastIndex(of: 10) else { continue }
                let complete = carry[carry.startIndex...nl]
                from += UInt64(complete.count)
                carry = Data(carry[carry.index(after: nl)...])
                consume(complete)
            }
            offsets[url.path] = from          // a half-written last line is re-read next time
        }

        private func consume(_ block: Data) {
            let needle = Array("\"usage\":{".utf8)
            block.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                var pos = 0
                while pos < raw.count {
                    let rest = raw.count - pos
                    let nl = memchr(base + pos, 10, rest)
                    let len = nl.map { base.distance(to: UnsafeRawPointer($0)) - pos } ?? rest
                    if len > 20, memmem(base + pos, len, needle, needle.count) != nil,
                       let line = String(data: Data(bytes: base + pos, count: len), encoding: .utf8), let (k, e) = parseUsageLine(line) {
                        entries[k] = e
                    }
                    pos += len + 1
                }
            }
        }
    }
}
