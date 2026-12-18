import Foundation
import Network
@preconcurrency import NetworkExtension
import os

/// The filter's state: the rule engine, the flows waiting for an answer and the link to the app.
/// Everything is touched on one serial queue.
final class FilterCore: @unchecked Sendable {
    static let shared = FilterCore()

    private let queue = DispatchQueue(label: "dev.ividi.FilterWall.Extension.core")
    private let log = Logger(subsystem: Identifiers.extensionBundleID, category: "filter")
    private let store: FileStore
    private var engine: RuleEngine
    private var blocklists: [Blocklist] = []
    private let resolver = CodeIdentityResolver()

    private struct Pending {
        let systemFlow: NEFilterFlow
        var flow: Flow
        let timeout: DispatchWorkItem
    }

    private var pending: [UUID: Pending] = [:]
    /// Open flows by the system's flow identifier, so reports can be matched back.
    private var open: [UUID: UUID] = [:]
    private var events: [FlowEvent] = []
    private var flushScheduled = false
    private weak var provider: NEFilterDataProvider?
    private var appConnection: NSXPCConnection?
    private let startedAt = Date()
    private let ownTeamID = CodeIdentityResolver.ownTeamID()
    private static let ownIdentifiers: Set<String> = [Identifiers.appBundleID, Identifiers.extensionBundleID]
    /// One-time rules already used, kept until the app stops sending them.
    private var consumed: Set<UUID> = []
    private static let consumedFile = "consumed.json"
    private var handled = 0
    private var configAppliedAt: Date?

    private static let configFile = "config.json"
    private static let blocklistsFile = "blocklists.json"

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        store = FileStore(directory: base.appendingPathComponent("FilterWall", isDirectory: true))
        let config = store.load(FilterConfig.self, from: Self.configFile) ?? FilterConfig(isSilent: true)
        blocklists = store.load([Blocklist].self, from: Self.blocklistsFile) ?? []
        consumed = Set(store.load([UUID].self, from: Self.consumedFile) ?? [])
        engine = RuleEngine(config: config, blocklists: blocklists)
    }

    func attach(_ provider: NEFilterDataProvider) {
        nonisolated(unsafe) let provider = provider
        queue.async { self.provider = provider }
    }

    func detach() {
        queue.async {
            self.provider = nil
            for item in self.pending.values { item.timeout.cancel() }
            self.pending.removeAll()
            self.open.removeAll()
        }
    }

    // MARK: Flows

    /// Called by the provider for each new flow. Returns the verdict to hand back to the system.
    func handle(_ systemFlow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let socketFlow = systemFlow as? NEFilterSocketFlow else { return .allow() }
        let app = resolver.identity(for: systemFlow.sourceAppAuditToken)
        let endpoint = Self.endpoint(of: socketFlow, local: false)
        let isInbound = systemFlow.direction == .inbound
        // A rule's port is the service's port: the remote one going out, this Mac's own coming in.
        let port = isInbound ? Self.endpoint(of: socketFlow, local: true).port : endpoint.port
        let request = FlowRequest(
            app: app, host: socketFlow.remoteHostname ?? systemFlow.url?.host, address: endpoint.address, port: port,
            proto: Self.transport(socketFlow.socketProtocol), direction: isInbound ? .inbound : .outbound)

        return queue.sync {
            if !engine.config.isBlockAll, SystemBypass.isEssential(request, ownIdentifiers: Self.ownIdentifiers, ownTeamID: ownTeamID) {
                return .allow()
            }
            let decision = engine.decide(request)
            handled += 1
            if let used = decision.consumedRuleID { remember(consumed: used) }
            var flow = Flow(
                id: UUID(), app: app, host: request.host, address: request.address, port: request.port, proto: request.proto,
                direction: request.direction, startedAt: Date(), state: decision.state, reason: decision.reason,
                ruleID: decision.ruleID, blocklistID: decision.blocklistID)
            if decision.wouldBlock { flow.wouldBlock = true }

            switch decision.action {
            case .allow:
                open[systemFlow.identifier] = flow.id
                emit(.opened(flow, consumedRule: decision.consumedRuleID))
                return Self.allowAndReport()
            case .block:
                flow.endedAt = flow.startedAt
                emit(.opened(flow, consumedRule: decision.consumedRuleID))
                return .drop()
            case nil:
                // Nobody to ask, or too many already waiting: apply the default straight away,
                // so a burst of connections can never leave the network hanging on alerts.
                guard pending.count < FilterConfig.maxWaitingFlows, let proxy = appProxy() else {
                    let fallback = engine.timeoutDecision()
                    flow.state = fallback.state
                    flow.reason = fallback.reason
                    if fallback.action == .allow { open[systemFlow.identifier] = flow.id } else { flow.endedAt = flow.startedAt }
                    emit(.opened(flow, consumedRule: nil))
                    return fallback.action == .allow ? Self.allowAndReport() : .drop()
                }
                let id = flow.id
                let limit = engine.config.decisionTimeout(for: flow.proto)
                flow.decideBy = flow.startedAt.addingTimeInterval(limit)
                let timeout = DispatchWorkItem { [weak self] in self?.resolve(id, action: nil) }
                let core = self
                pending[id] = Pending(systemFlow: systemFlow, flow: flow, timeout: timeout)
                queue.asyncAfter(deadline: .now() + limit, execute: timeout)
                emit(.opened(flow, consumedRule: nil))
                flush()
                proxy.requestDecision(IPCCoding.encode(flow)) { answer in
                    core.queue.async { core.resolve(id, action: RuleAction(rawValue: answer)) }
                }
                return .pause()
            }
        }
    }

    /// Resumes a paused flow. Must run on the queue. `nil` applies the default action.
    private func resolve(_ id: UUID, action: RuleAction?, because decision: Decision? = nil) {
        guard let item = pending.removeValue(forKey: id) else { return }
        item.timeout.cancel()
        let reason: VerdictReason = decision?.reason ?? (action == nil ? .alertTimeout : .userDecision)
        let final = action ?? engine.config.defaultAction
        if final == .allow {
            open[item.systemFlow.identifier] = id
            provider?.resumeFlow(item.systemFlow, with: Self.allowAndReport())
        } else {
            provider?.resumeFlow(item.systemFlow, with: NEFilterNewFlowVerdict.drop())
        }
        emit(.decided(id: id, state: final == .allow ? .allowed : .blocked, reason: reason, ruleID: decision?.ruleID))
    }

    func handle(_ report: NEFilterReport) {
        guard let systemFlow = report.flow else { return }
        let bytesIn = Int64(report.bytesInboundCount), bytesOut = Int64(report.bytesOutboundCount)
        let event = report.event
        let identifier = systemFlow.identifier
        queue.async {
            guard let id = self.open[identifier] else { return }
            switch event {
            case .flowClosed:
                self.open.removeValue(forKey: identifier)
                self.emit(.closed(id: id, bytesIn: bytesIn, bytesOut: bytesOut, at: Date()))
            case .statistics:
                self.emit(.traffic(id: id, bytesIn: bytesIn, bytesOut: bytesOut))
            default:
                break
            }
        }
    }

    private static func allowAndReport() -> NEFilterNewFlowVerdict {
        let verdict = NEFilterNewFlowVerdict.allow()
        verdict.shouldReport = true
        verdict.statisticsReportFrequency = .medium
        return verdict
    }

    private static func transport(_ socketProtocol: Int32) -> TransportProtocol {
        switch socketProtocol {
        case IPPROTO_TCP: .tcp
        case IPPROTO_UDP: .udp
        default: .other
        }
    }

    private static func endpoint(of flow: NEFilterSocketFlow, local: Bool) -> (address: String, port: Int) {
        if #available(macOS 15.0, *) {
            switch local ? flow.localFlowEndpoint : flow.remoteFlowEndpoint {
            case .hostPort(let host, let port):
                // Drop the interface suffix some addresses carry ("fe80::1%en0").
                let text = "\(host)".split(separator: "%").first.map(String.init) ?? ""
                return (text, Int(port.rawValue))
            default:
                return ("", 0)
            }
        }
        // Before macOS 15 the endpoint is an object with a host name and a port, read by key.
        guard let endpoint = flow.value(forKey: local ? "localEndpoint" : "remoteEndpoint") as? NSObject else { return ("", 0) }
        let host = endpoint.value(forKey: "hostname") as? String ?? ""
        let port = endpoint.value(forKey: "port") as? String ?? ""
        return (host, Int(port) ?? 0)
    }

    // MARK: Events to the app

    private func appProxy() -> FilterAppIPC? {
        appConnection?.remoteObjectProxyWithErrorHandler { [log] error in
            log.error("App connection failed: \(error.localizedDescription, privacy: .public)")
        } as? FilterAppIPC
    }

    private func emit(_ event: FlowEvent) {
        guard appConnection != nil else { return }
        events.append(event)
        guard !flushScheduled else { return }
        flushScheduled = true
        queue.asyncAfter(deadline: .now() + 0.25) { self.flush() }
    }

    private func flush() {
        flushScheduled = false
        guard !events.isEmpty, let proxy = appProxy() else {
            events.removeAll()
            return
        }
        proxy.flowEvents(IPCCoding.encode(events))
        events.removeAll(keepingCapacity: true)
    }

    // MARK: Calls from the app

    func setAppConnection(_ connection: NSXPCConnection?) {
        nonisolated(unsafe) let connection = connection
        queue.async {
            self.appConnection = connection
            // Tell the app which one-time rules were used while it was not listening.
            if connection != nil { for id in self.consumed { self.emit(.ruleConsumed(id)) } }
            if connection == nil {
                // The app went away: answer everything that was waiting with the default.
                for id in Array(self.pending.keys) { self.resolve(id, action: nil) }
                self.events.removeAll()
            }
        }
    }

    func clearAppConnection(ifMatches connection: NSXPCConnection) {
        nonisolated(unsafe) let connection = connection
        queue.async {
            guard self.appConnection === connection else { return }
            self.appConnection = nil
            for id in Array(self.pending.keys) { self.resolve(id, action: nil) }
            self.events.removeAll()
        }
    }

    func update(config: FilterConfig) {
        queue.async {
            // The app may still list a one-time rule that was used while it was away.
            var config = config
            let sent = Set(config.rules.map(\.id))
            config.rules.removeAll { self.consumed.contains($0.id) }
            if !self.consumed.isSubset(of: sent) {
                self.consumed.formIntersection(sent)
                self.persist(Array(self.consumed), as: Self.consumedFile)
            }
            self.engine.setConfig(config)
            self.configAppliedAt = Date()
            self.persist(config, as: Self.configFile)
            self.settleWaiting()
        }
    }

    func update(blocklists: [Blocklist]) {
        queue.async {
            self.blocklists = blocklists
            self.engine.setBlocklists(blocklists)
            self.persist(blocklists, as: Self.blocklistsFile)
            self.settleWaiting()
        }
    }

    /// New rules or lists may settle flows that were waiting for an answer. Must run on the queue.
    private func settleWaiting() {
        for (id, item) in pending.sorted(by: { $0.value.flow.startedAt < $1.value.flow.startedAt }) {
            let decision = engine.decide(item.flow.request)
            if let used = decision.consumedRuleID {
                remember(consumed: used)
                emit(.ruleConsumed(used))
            }
            if let action = decision.action, decision.reason != .defaultAction {
                resolve(id, action: action, because: decision)
            }
        }
    }

    /// Records a used one-time rule on disk, so it stays used across restarts. Must run on the queue.
    private func remember(consumed id: UUID) {
        consumed.insert(id)
        persist(Array(consumed), as: Self.consumedFile)
        persist(engine.config, as: Self.configFile)
    }

    func status() -> FilterStatus {
        queue.sync {
            FilterStatus(startedAt: startedAt, rules: engine.config.rules.count,
                         blocklistHosts: blocklists.reduce(0) { $0 + ($1.isEnabled ? $1.hosts.count : 0) },
                         waiting: pending.count, open: open.count, handled: handled,
                         configAppliedAt: configAppliedAt, isMonitoring: engine.config.isMonitoring)
        }
    }

    func appDidQuit(_ appKey: String) {
        queue.async {
            guard !self.engine.appDidQuit(appKey).isEmpty else { return }
            self.persist(self.engine.config, as: Self.configFile)
        }
    }

    private func persist(_ value: some Encodable, as name: String) {
        do {
            try store.save(value, as: name)
        } catch {
            log.error("Could not save \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
