import Foundation

/// The outcome of evaluating one connection.
struct Decision: Equatable, Sendable {
    /// `nil` means nothing decided it and the user should be asked.
    var action: RuleAction?
    var reason: VerdictReason
    var ruleID: UUID?
    var blocklistID: UUID?
    /// A one-time rule that this decision used up.
    var consumedRuleID: UUID?
    /// The filter is only watching: this was allowed, and would have been blocked otherwise.
    var wouldBlock = false

    var state: FlowState {
        switch action {
        case .allow: .allowed
        case .block: .blocked
        case nil: .pending
        }
    }
}

/// Decides what happens to a connection. No UI, no networking: only rules in, verdicts out.
///
/// Priority, in order:
/// 1. Block All blocks everything except loopback.
/// 2. A paused filter allows everything.
/// 3. The most specific enabled rule wins. A rule for one app beats a rule for every app;
///    an exact host or address beats a range, which beats a domain, which beats "anywhere";
///    then a port, a protocol and a direction each add weight.
/// 4. When two rules are equally specific, block wins; if still tied, the one higher in the list.
/// 5. A blocklist counts as a block rule for an exact host that applies to every app.
/// 6. With no match: silent mode applies the default action, otherwise the user is asked.
/// 7. While monitoring, steps 3 to 6 only record: a block becomes an allow marked "would block",
///    and nobody is asked. Block All still blocks.
struct RuleEngine: Sendable {
    private(set) var config: FilterConfig
    private var blocklists: [(id: UUID, hosts: Set<String>)] = []
    private var rangeCache: [String: IPRange] = [:]

    init(config: FilterConfig = FilterConfig(), blocklists: [Blocklist] = []) {
        self.config = config
        setBlocklists(blocklists)
        rebuildRangeCache()
    }

    mutating func setConfig(_ config: FilterConfig) {
        self.config = config
        rebuildRangeCache()
    }

    mutating func setBlocklists(_ lists: [Blocklist]) {
        blocklists = lists.filter(\.isEnabled).map { ($0.id, Set($0.hosts)) }
    }

    private mutating func rebuildRangeCache() {
        rangeCache = [:]
        for rule in config.rules {
            if case .addresses(let text) = rule.target, let range = IPRange(text) {
                rangeCache[text] = range
            }
        }
    }

    /// Evaluates a connection and uses up a matching one-time rule.
    mutating func decide(_ request: FlowRequest, now: Date = Date()) -> Decision {
        let decision = evaluate(request, now: now)
        if let consumed = decision.consumedRuleID {
            config.rules.removeAll { $0.id == consumed }
        }
        return decision
    }

    /// Evaluates a connection without changing any state.
    func evaluate(_ request: FlowRequest, now: Date = Date()) -> Decision {
        var decision = verdict(request, now: now)
        guard config.isMonitoring, decision.reason != .blockAll else { return decision }
        switch decision.action {
        case .block:
            decision.action = .allow
            decision.wouldBlock = true
        case nil:
            decision = Decision(action: .allow, reason: .monitoring)
        case .allow:
            break
        }
        return decision
    }

    /// What the rules say, before monitoring softens it.
    private func verdict(_ request: FlowRequest, now: Date) -> Decision {
        let address = IPAddress(request.address)
        if config.isBlockAll {
            if address?.isLoopback == true { return Decision(action: .allow, reason: .system) }
            return Decision(action: .block, reason: .blockAll)
        }
        if config.isPaused(at: now) { return Decision(action: .allow, reason: .paused) }
        if address?.isLoopback == true { return Decision(action: .allow, reason: .system) }

        var best: (rule: Rule, score: Int)?
        for rule in config.rules where rule.isEnabled && !rule.isExpired(now: now) {
            guard let score = score(rule, request, address) else { continue }
            if let current = best {
                let beats = score > current.score
                    || (score == current.score && rule.action == .block && current.rule.action == .allow)
                if beats { best = (rule, score) }
            } else {
                best = (rule, score)
            }
        }

        if let listID = blocklistMatch(request.host) {
            let listScore = Self.exactTargetWeight
            if best == nil || best!.score < listScore || (best!.score == listScore && best!.rule.action == .allow) {
                return Decision(action: .block, reason: .blocklist, blocklistID: listID)
            }
        }

        if let best {
            let isOnce = best.rule.lifetime == .once
            return Decision(action: best.rule.action, reason: .rule, ruleID: best.rule.id,
                            consumedRuleID: isOnce ? best.rule.id : nil)
        }
        if config.isSilent { return Decision(action: config.defaultAction, reason: .defaultAction) }
        return Decision(action: nil, reason: .pending)
    }

    /// The decision applied when an alert gets no answer in time.
    func timeoutDecision() -> Decision {
        Decision(action: config.defaultAction, reason: .alertTimeout)
    }

    /// Removes "until quit" rules of an app that has just quit. Returns the removed ids.
    @discardableResult
    mutating func appDidQuit(_ appKey: String) -> [UUID] {
        Self.removeQuitRules(from: &config.rules, appKey: appKey)
    }

    @discardableResult
    static func removeQuitRules(from rules: inout [Rule], appKey: String) -> [UUID] {
        let removed = rules.filter { $0.lifetime == .untilQuit && $0.app?.key == appKey }.map(\.id)
        rules.removeAll { removed.contains($0.id) }
        return removed
    }

    @discardableResult
    static func removeExpired(from rules: inout [Rule], now: Date) -> [UUID] {
        let removed = rules.filter { $0.isExpired(now: now) }.map(\.id)
        rules.removeAll { removed.contains($0.id) }
        return removed
    }

    // MARK: Conflicts

    /// Why an enabled rule can never be the one that decides.
    enum Conflict: Equatable, Sendable {
        /// Another rule with the same conditions and the same action comes first.
        case duplicate(of: UUID)
        /// A block rule with the same conditions always wins over this allow rule.
        case overridden(by: UUID)

        var isDuplicate: Bool {
            if case .duplicate = self { return true }
            return false
        }
    }

    /// Finds rules that share their exact conditions with another enabled rule and so never apply.
    static func conflicts(in rules: [Rule], now: Date = Date()) -> [UUID: Conflict] {
        struct Conditions: Hashable {
            var app: String?
            var target: RuleTarget
            var ports: PortRange?
            var proto: TransportProtocol?
            var direction: FlowDirection?
        }
        var groups: [Conditions: [Rule]] = [:]
        for rule in rules where rule.isEnabled && !rule.isExpired(now: now) && rule.lifetime != .once {
            let target: RuleTarget = switch rule.target {
            case .host(let host): .host(HostName.normalize(host))
            case .domain(let domain): .domain(HostName.normalize(domain))
            default: rule.target
            }
            let key = Conditions(app: rule.app?.key, target: target, ports: rule.ports, proto: rule.proto, direction: rule.direction)
            groups[key, default: []].append(rule)
        }
        var result: [UUID: Conflict] = [:]
        for group in groups.values where group.count > 1 {
            // The winner is the first block rule, or the first rule when none blocks.
            let winner = group.first { $0.action == .block } ?? group[0]
            for rule in group where rule.id != winner.id {
                result[rule.id] = rule.action == winner.action ? .duplicate(of: winner.id) : .overridden(by: winner.id)
            }
        }
        return result
    }

    // MARK: Matching

    static let appWeight = 100
    static let exactTargetWeight = 40
    static let rangeTargetWeight = 30
    static let domainTargetWeight = 20
    static let singlePortWeight = 8
    static let portRangeWeight = 6
    static let protocolWeight = 2
    static let directionWeight = 1

    /// The specificity of a rule for this request, or `nil` when it does not match.
    private func score(_ rule: Rule, _ request: FlowRequest, _ address: IPAddress?) -> Int? {
        var total = 0
        if let app = rule.app {
            guard app.key == request.app.key else { return nil }
            total += Self.appWeight
        }
        switch rule.target {
        case .any:
            break
        case .host(let host):
            guard let requested = request.host, HostName.normalize(requested) == HostName.normalize(host) else { return nil }
            total += Self.exactTargetWeight
        case .domain(let domain):
            guard let requested = request.host, HostName.matches(requested, domain: domain) else { return nil }
            total += Self.domainTargetWeight
        case .addresses(let text):
            guard let address, let range = rangeCache[text] ?? IPRange(text), range.contains(address) else { return nil }
            total += range.isSingle ? Self.exactTargetWeight : Self.rangeTargetWeight
        }
        if let ports = rule.ports {
            guard ports.contains(request.port) else { return nil }
            total += ports.isSingle ? Self.singlePortWeight : Self.portRangeWeight
        }
        if let proto = rule.proto {
            guard proto == request.proto else { return nil }
            total += Self.protocolWeight
        }
        if let direction = rule.direction {
            guard direction == request.direction else { return nil }
            total += Self.directionWeight
        }
        return total
    }

    static func specificity(of rule: Rule) -> Int {
        var total = rule.app == nil ? 0 : appWeight
        switch rule.target {
        case .any: break
        case .host: total += exactTargetWeight
        case .domain: total += domainTargetWeight
        case .addresses(let text): total += (IPRange(text)?.isSingle ?? false) ? exactTargetWeight : rangeTargetWeight
        }
        if let ports = rule.ports { total += ports.isSingle ? singlePortWeight : portRangeWeight }
        if rule.proto != nil { total += protocolWeight }
        if rule.direction != nil { total += directionWeight }
        return total
    }

    /// Looks the host up in the enabled lists, then each parent domain.
    private func blocklistMatch(_ host: String?) -> UUID? {
        guard let host, !blocklists.isEmpty else { return nil }
        var candidate = Substring(HostName.normalize(host))
        while true {
            let key = String(candidate)
            for list in blocklists where list.hosts.contains(key) { return list.id }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = candidate[candidate.index(after: dot)...]
            guard candidate.contains(".") else { return nil }
        }
    }
}

/// Traffic the filter never interferes with, so the Mac can always start up and resolve names.
enum SystemBypass {
    static let essentialSigningIDs: Set<String> = [
        "com.apple.mDNSResponder", "com.apple.configd", "com.apple.trustd", "com.apple.timed",
        "com.apple.netbiosd", "com.apple.apsd", "com.apple.nsurlsessiond",
    ]

    /// `ownIdentifiers` and `ownTeamID` describe FilterWall itself, whose own traffic is never filtered.
    static func isEssential(_ request: FlowRequest, ownIdentifiers: Set<String>, ownTeamID: String?) -> Bool {
        if IPAddress(request.address)?.isLoopback == true { return true }
        let app = request.app
        guard app.isSigned else { return false }
        if let ownTeamID, !ownTeamID.isEmpty, app.teamID == ownTeamID, ownIdentifiers.contains(app.signingID) { return true }
        // Signed with no team means signed by Apple: only the system's own code gets past here.
        guard (app.teamID ?? "").isEmpty else { return false }
        if essentialSigningIDs.contains(app.signingID) { return true }
        // DHCP and name resolution keep the network itself working.
        return request.proto == .udp && [53, 67, 68, 546, 547, 5353].contains(request.port) && app.signingID.hasPrefix("com.apple.")
    }
}
