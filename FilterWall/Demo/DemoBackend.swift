import Foundation

/// Simulates traffic and runs it through the same rule engine the real filter uses.
@MainActor
final class DemoBackend: FilterBackend {
    var onEvents: (([FlowEvent]) -> Void)?
    var onSync: ((SyncState) -> Void)?

    private var engine = RuleEngine()
    private let startedAt = Date()
    private var handled = 0
    private var blocklistHosts = 0
    private var configAppliedAt: Date?
    private var random: DemoRandom
    private var timer: Timer?
    private var tick = 0
    private var nextFlowTick = 2
    private let isScripted: Bool

    private struct Live {
        var flow: Flow
        var remainingTicks: Int
        var rateIn: Int64
        var rateOut: Int64
    }

    private var live: [UUID: Live] = [:]
    private var pending: [UUID: (flow: Flow, deadline: Date)] = [:]

    /// Four simulation steps per second.
    private static let interval: TimeInterval = 0.25

    init(scripted: Bool) {
        isScripted = scripted
        random = DemoRandom(seeded: scripted)
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        live.removeAll()
        pending.removeAll()
    }

    func apply(config: FilterConfig) {
        engine.setConfig(config)
        configAppliedAt = Date()
        onSync?(.applied(Date()))
        var events: [FlowEvent] = []
        // Rules added since may settle what was waiting.
        for (id, item) in pending.sorted(by: { $0.value.flow.startedAt < $1.value.flow.startedAt }) {
            let decision = engine.decide(item.flow.request)
            if let used = decision.consumedRuleID { events.append(.ruleConsumed(used)) }
            guard let action = decision.action, decision.reason != .defaultAction else { continue }
            events.append(settle(id, action: action, reason: decision.reason, ruleID: decision.ruleID))
        }
        // A timed pause that ran out, Block All and new block rules cut connections that are already open.
        for (id, item) in live where engine.evaluate(item.flow.request).action == .block {
            live.removeValue(forKey: id)
            events.append(.closed(id: id, bytesIn: item.flow.bytesIn, bytesOut: item.flow.bytesOut, at: Date()))
        }
        if !events.isEmpty { onEvents?(events) }
    }

    func apply(blocklists: [Blocklist]) {
        engine.setBlocklists(blocklists)
        blocklistHosts = blocklists.reduce(0) { $0 + ($1.isEnabled ? $1.hosts.count : 0) }
    }

    func status() async -> FilterStatus? {
        FilterStatus(startedAt: startedAt, rules: engine.config.rules.count, blocklistHosts: blocklistHosts,
                     waiting: pending.count, open: live.count, handled: handled,
                     configAppliedAt: configAppliedAt, isMonitoring: engine.config.isMonitoring)
    }

    func resolve(flowID: UUID, action: RuleAction) {
        guard pending[flowID] != nil else { return }
        onEvents?([settle(flowID, action: action, reason: .userDecision, ruleID: nil)])
    }

    func appDidQuit(_ appKey: String) {
        engine.appDidQuit(appKey)
    }

    // MARK: Simulation

    private func step() {
        tick += 1
        let now = Date()
        var events: [FlowEvent] = []

        for (id, item) in pending where now >= item.deadline {
            let fallback = engine.timeoutDecision()
            events.append(settle(id, action: fallback.action ?? .allow, reason: .alertTimeout, ruleID: nil))
        }

        if tick % 4 == 0 {
            for id in Array(live.keys) {
                guard var item = live[id] else { continue }
                item.remainingTicks -= 1
                let jitter = Double.random(in: 0.3...1.6, using: &random)
                item.flow.bytesIn += Int64(Double(item.rateIn) * jitter)
                item.flow.bytesOut += Int64(Double(item.rateOut) * jitter)
                if item.remainingTicks <= 0 {
                    live.removeValue(forKey: id)
                    events.append(.closed(id: id, bytesIn: item.flow.bytesIn, bytesOut: item.flow.bytesOut, at: now))
                } else {
                    live[id] = item
                    events.append(.traffic(id: id, bytesIn: item.flow.bytesIn, bytesOut: item.flow.bytesOut))
                }
            }
        }

        if isScripted, tick == 6 {
            // UI tests rely on one predictable alert shortly after launch.
            let app = DemoCatalog.apps.first { $0.identity.name == "Quill Chat" }!
            if let event = open(app, app.endpoints[0], at: now) { events.append(event) }
        } else if tick >= nextFlowTick {
            nextFlowTick = tick + Int.random(in: 1...5, using: &random)
            let burst = Int.random(in: 1...10, using: &random) > 8 ? 3 : 1
            for _ in 0..<burst {
                if let event = spawn(at: now) { events.append(event) }
            }
        }
        if !events.isEmpty { onEvents?(events) }
    }

    private func spawn(at now: Date) -> FlowEvent? {
        let total = DemoCatalog.apps.reduce(0) { $0 + $1.weight }
        var pick = Int.random(in: 0..<total, using: &random)
        guard let app = DemoCatalog.apps.first(where: { pick -= $0.weight; return pick < 0 }),
              let endpoint = app.endpoints.randomElement(using: &random) else { return nil }
        return open(app, endpoint, at: now)
    }

    private func open(_ app: DemoCatalog.App, _ endpoint: DemoCatalog.Endpoint, at now: Date) -> FlowEvent? {
        let request = FlowRequest(app: app.identity, host: endpoint.host, address: DemoCatalog.address(for: endpoint.host),
                                  port: endpoint.port, proto: endpoint.proto, direction: endpoint.direction)
        let decision = engine.decide(request, now: now)
        if decision.action == nil {
            // Keep the alerts calm: one per app, a few at most.
            let alreadyAsking = pending.values.contains { $0.flow.app == app.identity }
            if alreadyAsking || pending.count >= 3 { return nil }
        }
        var flow = Flow(id: UUID(), app: app.identity, host: endpoint.host, address: request.address, port: endpoint.port,
                        proto: endpoint.proto, direction: endpoint.direction, startedAt: now, state: decision.state,
                        reason: decision.reason, ruleID: decision.ruleID, blocklistID: decision.blocklistID)
        if decision.wouldBlock { flow.wouldBlock = true }
        handled += 1
        switch decision.action {
        case .allow: track(flow)
        case .block: flow.endedAt = now
        case nil:
            let deadline = now.addingTimeInterval(engine.config.decisionTimeout(for: flow.proto))
            flow.decideBy = deadline
            pending[flow.id] = (flow, deadline)
        }
        return .opened(flow, consumedRule: decision.consumedRuleID)
    }

    private func track(_ flow: Flow) {
        let isStream = flow.host?.contains("stream") == true || flow.host?.contains("video") == true
        let scale: Int64 = isStream ? 40 : 1
        live[flow.id] = Live(flow: flow, remainingTicks: Int.random(in: 2...(isStream ? 60 : 18), using: &random),
                             rateIn: Int64.random(in: 800...60_000, using: &random) * scale,
                             rateOut: Int64.random(in: 200...9_000, using: &random))
    }

    private func settle(_ id: UUID, action: RuleAction, reason: VerdictReason, ruleID: UUID?) -> FlowEvent {
        if let item = pending.removeValue(forKey: id), action == .allow {
            var flow = item.flow
            flow.state = .allowed
            track(flow)
        }
        return .decided(id: id, state: action == .allow ? .allowed : .blocked, reason: reason, ruleID: ruleID)
    }
}
