import Foundation

/// The identity of the program behind a connection.
/// Signed code is keyed by its signing identifier and team; unsigned code by its path.
struct AppIdentity: Codable, Hashable, Sendable, Identifiable {
    var signingID: String
    var teamID: String?
    var name: String
    var path: String?
    var isSigned: Bool

    init(signingID: String, teamID: String? = nil, name: String, path: String? = nil, isSigned: Bool = true) {
        self.signingID = signingID
        self.teamID = teamID
        self.name = name
        self.path = path
        self.isSigned = isSigned
    }

    var key: String {
        guard isSigned else { return "path:" + (path ?? signingID) }
        if let teamID, !teamID.isEmpty { return teamID + "." + signingID }
        return signingID
    }

    var id: String { key }

    static func == (lhs: AppIdentity, rhs: AppIdentity) -> Bool { lhs.key == rhs.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

enum FlowDirection: String, Codable, Sendable, CaseIterable {
    case outbound, inbound
}

enum TransportProtocol: String, Codable, Sendable, CaseIterable {
    case tcp, udp, other
}

enum RuleAction: String, Codable, Sendable, CaseIterable {
    case allow, block
}

enum FlowState: String, Codable, Sendable, CaseIterable {
    case allowed, blocked, pending
}

/// Why a flow got its verdict.
enum VerdictReason: String, Codable, Sendable, CaseIterable {
    case rule, blocklist, blockAll, defaultAction, userDecision, alertTimeout, paused, system, failOpen, pending
}

/// What the rule engine needs to know about a connection attempt.
struct FlowRequest: Sendable {
    var app: AppIdentity
    var host: String?
    var address: String
    var port: Int
    var proto: TransportProtocol
    var direction: FlowDirection
}

struct Flow: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var app: AppIdentity
    var host: String?
    var address: String
    var port: Int
    var proto: TransportProtocol
    var direction: FlowDirection
    var startedAt: Date
    var endedAt: Date?
    var bytesIn: Int64 = 0
    var bytesOut: Int64 = 0
    var state: FlowState
    var reason: VerdictReason
    var ruleID: UUID?
    var blocklistID: UUID?
    /// While the flow waits for an answer: when the default will be applied instead.
    var decideBy: Date?

    var displayHost: String {
        if let host, !host.isEmpty { return host }
        return address
    }

    var isOpen: Bool { endedAt == nil && state != .blocked }

    var request: FlowRequest {
        FlowRequest(app: app, host: host, address: address, port: port, proto: proto, direction: direction)
    }

    func duration(now: Date) -> TimeInterval {
        max(0, (endedAt ?? now).timeIntervalSince(startedAt))
    }
}

/// The destination part of a rule.
enum RuleTarget: Codable, Hashable, Sendable {
    case any
    /// One exact host name.
    case host(String)
    /// A domain and every subdomain under it.
    case domain(String)
    /// A single address, a CIDR block or a first-last range.
    case addresses(String)

    var kind: Kind {
        switch self {
        case .any: .any
        case .host: .host
        case .domain: .domain
        case .addresses: .addresses
        }
    }

    var value: String {
        switch self {
        case .any: ""
        case .host(let value), .domain(let value), .addresses(let value): value
        }
    }

    enum Kind: String, CaseIterable, Sendable {
        case any, host, domain, addresses
    }

    static func make(_ kind: Kind, _ value: String) -> RuleTarget {
        let trimmed = value.trimmingCharacters(in: .whitespaces).lowercased()
        switch kind {
        case .any: return .any
        case .host: return .host(trimmed)
        case .domain:
            var domain = trimmed
            if domain.hasPrefix("*.") { domain.removeFirst(2) }
            return .domain(domain)
        case .addresses: return .addresses(trimmed)
        }
    }
}

struct PortRange: Codable, Hashable, Sendable {
    var lower: Int
    var upper: Int

    init(_ lower: Int, _ upper: Int? = nil) {
        let high = upper ?? lower
        self.lower = min(lower, high)
        self.upper = max(lower, high)
    }

    /// Accepts "443" or "8000-8100".
    init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard (1...2).contains(parts.count), let first = Int(parts[0]) else { return nil }
        let second = parts.count == 2 ? Int(parts[1]) : first
        guard let second, (1...65535).contains(first), (1...65535).contains(second) else { return nil }
        self.init(first, second)
    }

    var isSingle: Bool { lower == upper }
    func contains(_ port: Int) -> Bool { port >= lower && port <= upper }
    var text: String { isSingle ? "\(lower)" : "\(lower)-\(upper)" }
}

enum RuleLifetime: Codable, Hashable, Sendable {
    case forever
    /// Applies to the next matching connection, then removes itself.
    case once
    /// Stays until the app it belongs to quits.
    case untilQuit
    case until(Date)

    var kind: Kind {
        switch self {
        case .forever: .forever
        case .once: .once
        case .untilQuit: .untilQuit
        case .until: .until
        }
    }

    enum Kind: String, CaseIterable, Sendable {
        case once, untilQuit, until, forever
    }
}

struct Rule: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// `nil` applies the rule to every app.
    var app: AppIdentity?
    var action: RuleAction
    var target: RuleTarget = .any
    var ports: PortRange?
    var proto: TransportProtocol?
    var direction: FlowDirection?
    var lifetime: RuleLifetime = .forever
    var isEnabled = true
    var notes = ""
    var createdAt = Date()

    func isExpired(now: Date) -> Bool {
        if case .until(let date) = lifetime { return now >= date }
        return false
    }
}

struct Profile: Codable, Identifiable, Hashable, Sendable {
    enum Builtin: String, Codable, Sendable, CaseIterable {
        case home, work, publicWiFi
    }

    var id = UUID()
    var name: String
    var builtin: Builtin?
    var rules: [Rule] = []
    var defaultAction: RuleAction = .allow

    static func defaults() -> [Profile] {
        [
            Profile(name: "Home", builtin: .home, defaultAction: .allow),
            Profile(name: "Work", builtin: .work, defaultAction: .allow),
            Profile(name: "Public Wi-Fi", builtin: .publicWiFi, defaultAction: .block),
        ]
    }
}

struct Blocklist: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var isEnabled = true
    var hosts: [String]
    var importedAt = Date()
}

/// Everything the engine needs to decide, and what the app sends to the filter.
struct FilterConfig: Codable, Equatable, Sendable {
    var rules: [Rule] = []
    var defaultAction: RuleAction = .allow
    /// Silent mode: never ask, apply the default.
    var isSilent = false
    var isBlockAll = false
    var isPaused = false
    var alertTimeout: TimeInterval = 30
    /// When a timed pause ends by itself. `nil` with `isPaused` means paused until resumed.
    var pausedUntil: Date?

    func isPaused(at now: Date) -> Bool {
        guard isPaused else { return false }
        if let pausedUntil { return now < pausedUntil }
        return true
    }

    /// The longest a flow may wait for an answer. The system drops a UDP flow that stays
    /// paused for 10 seconds, so those get a shorter limit than the user's setting.
    func decisionTimeout(for proto: TransportProtocol) -> TimeInterval {
        proto == .tcp ? alertTimeout : min(alertTimeout, FilterConfig.datagramDecisionLimit)
    }

    static let datagramDecisionLimit: TimeInterval = 8
    /// More flows than this waiting at once get the default action instead of an alert.
    static let maxWaitingFlows = 24
}

struct LogEntry: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var appKey: String
    var appName: String
    var host: String
    var address: String
    var port: Int
    var proto: TransportProtocol
    var direction: FlowDirection
    var action: RuleAction
    var reason: VerdictReason
    var bytesIn: Int64 = 0
    var bytesOut: Int64 = 0
    var duration: TimeInterval = 0

    /// Allowed only because nothing said otherwise: worth a look, and maybe a rule.
    var needsReview: Bool {
        action == .allow && (reason == .defaultAction || reason == .alertTimeout)
    }

    init(flow: Flow, now: Date) {
        id = flow.id
        date = flow.startedAt
        appKey = flow.app.key
        appName = flow.app.name
        host = flow.displayHost
        address = flow.address
        port = flow.port
        proto = flow.proto
        direction = flow.direction
        action = flow.state == .blocked ? .block : .allow
        reason = flow.reason
        bytesIn = flow.bytesIn
        bytesOut = flow.bytesOut
        duration = flow.duration(now: now)
    }
}

struct TrafficSample: Codable, Hashable, Sendable, Identifiable {
    var date: Date
    var bytesIn: Int64 = 0
    var bytesOut: Int64 = 0
    var allowed = 0
    var blocked = 0

    var id: Date { date }
}

/// One change reported by the filter.
enum FlowEvent: Codable, Sendable {
    case opened(Flow, consumedRule: UUID?)
    case decided(id: UUID, state: FlowState, reason: VerdictReason, ruleID: UUID?)
    case traffic(id: UUID, bytesIn: Int64, bytesOut: Int64)
    case closed(id: UUID, bytesIn: Int64, bytesOut: Int64, at: Date)
}
