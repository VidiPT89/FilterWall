import Foundation

enum TrafficRange: String, CaseIterable, Sendable, Codable {
    case minute, hour, day

    /// The width of one bar, in seconds.
    var bucket: TimeInterval {
        switch self {
        case .minute: 1
        case .hour: 60
        case .day: 900
        }
    }

    var capacity: Int {
        switch self {
        case .minute: 60
        case .hour: 60
        case .day: 96
        }
    }
}

/// A rolling window of fixed-width traffic buckets.
struct TrafficSeries: Codable, Sendable, Equatable {
    let bucket: TimeInterval
    let capacity: Int
    private var slots: [Int: TrafficSample] = [:]

    init(bucket: TimeInterval, capacity: Int) {
        self.bucket = bucket
        self.capacity = capacity
    }

    private func slot(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / bucket).rounded(.down))
    }

    mutating func record(at date: Date, bytesIn: Int64 = 0, bytesOut: Int64 = 0, allowed: Int = 0, blocked: Int = 0) {
        let index = slot(date)
        var sample = slots[index] ?? TrafficSample(date: Date(timeIntervalSince1970: Double(index) * bucket))
        sample.bytesIn += bytesIn
        sample.bytesOut += bytesOut
        sample.allowed += allowed
        sample.blocked += blocked
        slots[index] = sample
        if slots.count > capacity * 2 { prune(now: date) }
    }

    mutating func prune(now: Date) {
        let oldest = slot(now) - capacity + 1
        slots = slots.filter { $0.key >= oldest }
    }

    /// Exactly `capacity` samples ending at `now`, oldest first, with empty gaps filled in.
    func samples(now: Date) -> [TrafficSample] {
        let last = slot(now)
        return ((last - capacity + 1)...last).map { index in
            slots[index] ?? TrafficSample(date: Date(timeIntervalSince1970: Double(index) * bucket))
        }
    }
}

/// Traffic over the last minute, hour and day, plus the counters for today.
struct TrafficStats: Codable, Sendable, Equatable {
    private var minute = TrafficSeries(bucket: TrafficRange.minute.bucket, capacity: TrafficRange.minute.capacity)
    private var hour = TrafficSeries(bucket: TrafficRange.hour.bucket, capacity: TrafficRange.hour.capacity)
    private var day = TrafficSeries(bucket: TrafficRange.day.bucket, capacity: TrafficRange.day.capacity)
    private(set) var allowedToday = 0
    private(set) var blockedToday = 0
    private var dayStart = Date.distantPast

    init() {}

    mutating func record(at date: Date, bytesIn: Int64 = 0, bytesOut: Int64 = 0, allowed: Int = 0, blocked: Int = 0,
                         calendar: Calendar = .current) {
        rollDay(now: date, calendar: calendar)
        minute.record(at: date, bytesIn: bytesIn, bytesOut: bytesOut, allowed: allowed, blocked: blocked)
        hour.record(at: date, bytesIn: bytesIn, bytesOut: bytesOut, allowed: allowed, blocked: blocked)
        day.record(at: date, bytesIn: bytesIn, bytesOut: bytesOut, allowed: allowed, blocked: blocked)
        allowedToday += allowed
        blockedToday += blocked
    }

    mutating func rollDay(now: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        if start != dayStart {
            dayStart = start
            allowedToday = 0
            blockedToday = 0
        }
    }

    func samples(_ range: TrafficRange, now: Date) -> [TrafficSample] {
        switch range {
        case .minute: minute.samples(now: now)
        case .hour: hour.samples(now: now)
        case .day: day.samples(now: now)
        }
    }

    /// Bytes per second, averaged over the last few full seconds.
    func currentRate(now: Date, window: Int = 3) -> (bytesIn: Double, bytesOut: Double) {
        let recent = minute.samples(now: now).dropLast().suffix(window)
        guard !recent.isEmpty else { return (0, 0) }
        let count = Double(recent.count)
        return (Double(recent.reduce(0) { $0 + $1.bytesIn }) / count, Double(recent.reduce(0) { $0 + $1.bytesOut }) / count)
    }
}

struct RankedItem: Identifiable, Hashable, Sendable {
    var key: String
    var name: String
    var bytes: Int64
    var connections: Int
    var blocked: Int

    var id: String { key }
}

enum UsageRanking {
    static func topApps(_ entries: some Sequence<LogEntry>, since: Date, limit: Int) -> [RankedItem] {
        rank(entries, since: since, limit: limit, key: \.appKey, name: \.appName)
    }

    static func topHosts(_ entries: some Sequence<LogEntry>, since: Date, limit: Int) -> [RankedItem] {
        rank(entries, since: since, limit: limit, key: \.host, name: \.host)
    }

    private static func rank(_ entries: some Sequence<LogEntry>, since: Date, limit: Int,
                             key: KeyPath<LogEntry, String>, name: KeyPath<LogEntry, String>) -> [RankedItem] {
        var totals: [String: RankedItem] = [:]
        for entry in entries where entry.date >= since {
            var item = totals[entry[keyPath: key]]
                ?? RankedItem(key: entry[keyPath: key], name: entry[keyPath: name], bytes: 0, connections: 0, blocked: 0)
            item.bytes += entry.bytesIn + entry.bytesOut
            item.connections += 1
            if entry.action == .block { item.blocked += 1 }
            totals[item.key] = item
        }
        return totals.values
            .sorted { ($0.connections, $0.bytes, $1.name) > ($1.connections, $1.bytes, $0.name) }
            .prefix(limit).map { $0 }
    }
}

enum ByteFormat {
    /// "1.4 MB" style, with a fixed number of digits so numbers do not jitter.
    static func string(_ bytes: Int64, decimalSeparator: String = ".") -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(max(0, bytes))
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        let text = unit == 0 ? String(Int(value)) : String(format: value >= 100 ? "%.0f" : "%.1f", value)
        return text.replacingOccurrences(of: ".", with: decimalSeparator) + " " + units[unit]
    }
}
