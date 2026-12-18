import Foundation

struct LogFilter: Equatable, Sendable {
    var text = ""
    var appKey: String?
    var host: String?
    var action: RuleAction?
    /// Only connections that were allowed without a rule.
    var needsReview = false
    /// Only connections that monitoring let through and would otherwise be blocked.
    var wouldBlock = false
    var from: Date?
    var to: Date?

    var isEmpty: Bool { self == LogFilter() }

    func matches(_ entry: LogEntry) -> Bool {
        if let action, entry.action != action { return false }
        if needsReview, !entry.needsReview { return false }
        if wouldBlock, entry.wouldBlock != true { return false }
        if let appKey, entry.appKey != appKey { return false }
        if let host, !host.isEmpty, !HostName.matches(entry.host, domain: host) { return false }
        if let from, entry.date < from { return false }
        if let to, entry.date > to { return false }
        let needle = text.trimmingCharacters(in: .whitespaces)
        if !needle.isEmpty {
            let found = entry.appName.localizedCaseInsensitiveContains(needle)
                || entry.host.localizedCaseInsensitiveContains(needle)
                || entry.address.localizedCaseInsensitiveContains(needle)
                || String(entry.port) == needle
            if !found { return false }
        }
        return true
    }
}

/// The history of decided connections, oldest first, with a size and an age limit.
struct LogStore: Sendable {
    private(set) var entries: [LogEntry] = []
    var maxEntries: Int
    var maxAge: TimeInterval

    static let defaultMaxEntries = 50_000
    static let defaultMaxAge: TimeInterval = 7 * 24 * 3600

    init(entries: [LogEntry] = [], maxEntries: Int = LogStore.defaultMaxEntries, maxAge: TimeInterval = LogStore.defaultMaxAge) {
        self.entries = entries
        self.maxEntries = maxEntries
        self.maxAge = maxAge
    }

    mutating func append(_ entry: LogEntry) {
        entries.append(entry)
    }

    /// Updates the totals of a recent entry once its connection moves data or closes.
    @discardableResult
    mutating func update(id: UUID, bytesIn: Int64, bytesOut: Int64, duration: TimeInterval, searchLimit: Int = 4000) -> LogEntry? {
        // Most updates are for recent entries; a connection that stayed open for long is found by the full pass.
        let lowest = max(0, entries.count - searchLimit)
        let index = entries[lowest...].lastIndex { $0.id == id } ?? entries[..<lowest].lastIndex { $0.id == id }
        guard let index else { return nil }
        entries[index].bytesIn = bytesIn
        entries[index].bytesOut = bytesOut
        entries[index].duration = duration
        return entries[index]
    }

    /// Keeps the last line written for each connection: a connection saved while open is saved again when it closes.
    static func deduplicated(_ entries: [LogEntry]) -> [LogEntry] {
        var last: [UUID: Int] = [:]
        for (index, entry) in entries.enumerated() { last[entry.id] = index }
        guard last.count != entries.count else { return entries }
        return entries.enumerated().filter { last[$0.element.id] == $0.offset }.map(\.element)
    }

    /// Drops what is too old or beyond the size limit. Returns true when anything was removed.
    @discardableResult
    mutating func trim(now: Date) -> Bool {
        let before = entries.count
        let cutoff = now.addingTimeInterval(-maxAge)
        if let first = entries.first, first.date < cutoff {
            entries.removeAll { $0.date < cutoff }
        }
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        return entries.count != before
    }

    mutating func removeAll() {
        entries.removeAll()
    }

    /// Newest first.
    func filtered(_ filter: LogFilter) -> [LogEntry] {
        if filter.isEmpty { return entries.reversed() }
        return entries.reversed().filter(filter.matches)
    }

    // MARK: Export

    static let csvHeader = "date,app,host,address,port,protocol,direction,action,reason,bytes_in,bytes_out,duration_s,would_block"

    /// With `hidingAddresses`, each host and address is replaced by a stand-in ("host-1", "address-1")
    /// that stays the same within the file, so the shape of the traffic survives but not where it went.
    static func csv(_ entries: [LogEntry], hidingAddresses: Bool = false) -> String {
        let formatter = ISO8601DateFormatter()
        var lines = [csvHeader]
        lines.reserveCapacity(entries.count + 1)
        var hosts: [String: String] = [:], addresses: [String: String] = [:]
        func standIn(_ value: String, in known: inout [String: String], prefix: String) -> String {
            if let name = known[value] { return name }
            let name = "\(prefix)-\(known.count + 1)"
            known[value] = name
            return name
        }
        for entry in entries {
            var host = entry.host, address = entry.address
            if hidingAddresses {
                // An entry with no host name shows its address in both columns.
                let hostIsAddress = host == address || IPAddress(host) != nil
                address = address.isEmpty ? "" : standIn(address, in: &addresses, prefix: "address")
                host = hostIsAddress ? standIn(entry.host, in: &addresses, prefix: "address") : standIn(host, in: &hosts, prefix: "host")
            }
            let fields = [
                formatter.string(from: entry.date), entry.appName, host, address, String(entry.port),
                entry.proto.rawValue, entry.direction.rawValue, entry.action.rawValue, entry.reason.rawValue,
                String(entry.bytesIn), String(entry.bytesOut), String(format: "%.1f", entry.duration),
                entry.wouldBlock == true ? "true" : "false",
            ]
            lines.append(fields.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func csvField(_ value: String) -> String {
        // Leading =, +, - or @ would be read as a formula by a spreadsheet.
        var text = value
        if let first = text.first, "=+-@".contains(first) { text = "'" + text }
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Line-based storage

    static func encodeLines(_ entries: some Sequence<LogEntry>) -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        var data = Data()
        for entry in entries {
            guard let line = try? encoder.encode(entry) else { continue }
            data.append(line)
            data.append(0x0A)
        }
        return data
    }

    /// Reads one entry per line and skips lines that are damaged.
    static func decodeLines(_ data: Data) -> [LogEntry] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return data.split(separator: 0x0A).compactMap { try? decoder.decode(LogEntry.self, from: $0) }
    }
}
