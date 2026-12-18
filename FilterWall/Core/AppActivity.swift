import Foundation

/// What one app did on the network, added up from the log.
struct AppActivity: Identifiable, Hashable, Sendable {
    var key: String
    var name: String
    var allowed = 0
    var blocked = 0
    var bytesIn: Int64 = 0
    var bytesOut: Int64 = 0
    var lastSeen: Date?
    var hosts: Set<String> = []

    var id: String { key }
    var connections: Int { allowed + blocked }
    var bytes: Int64 { bytesIn + bytesOut }

    /// One entry per app, the most recently active first.
    static func summarize(_ entries: some Sequence<LogEntry>) -> [AppActivity] {
        var byKey: [String: AppActivity] = [:]
        for entry in entries {
            var item = byKey[entry.appKey] ?? AppActivity(key: entry.appKey, name: entry.appName)
            if entry.action == .block { item.blocked += 1 } else { item.allowed += 1 }
            item.bytesIn += entry.bytesIn
            item.bytesOut += entry.bytesOut
            if item.lastSeen.map({ entry.date > $0 }) ?? true { item.lastSeen = entry.date }
            if item.hosts.count < 500 { item.hosts.insert(entry.host) }
            byKey[entry.appKey] = item
        }
        return byKey.values.sorted { ($0.lastSeen ?? .distantPast, $1.name) > ($1.lastSeen ?? .distantPast, $0.name) }
    }
}

/// How the rules treat one app as a whole.
enum AppPolicy: Equatable, Sendable {
    /// No rule mentions the app: it gets alerts, or the default in silent mode.
    case ask
    /// One rule covers everything the app does.
    case always(RuleAction)
    /// Only some destinations have rules.
    case custom(rules: Int)

    static func of(appKey: String, in rules: [Rule], now: Date = Date()) -> AppPolicy {
        let own = rules.filter { $0.app?.key == appKey && $0.isEnabled && !$0.isExpired(now: now) }
        if let blanket = own.filter(\.coversWholeApp).first(where: { $0.action == .block }) ?? own.first(where: \.coversWholeApp) {
            let exceptions = own.count - own.filter(\.coversWholeApp).count
            return exceptions == 0 ? .always(blanket.action) : .custom(rules: own.count)
        }
        return own.isEmpty ? .ask : .custom(rules: own.count)
    }
}

extension Rule {
    /// True for a lasting rule that applies to every connection of its app.
    var coversWholeApp: Bool {
        app != nil && target == .any && ports == nil && proto == nil && direction == nil && lifetime == .forever
    }
}
