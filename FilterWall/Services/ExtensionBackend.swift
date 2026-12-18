import Foundation

/// Talks to the filter extension over XPC and keeps the connection alive.
@MainActor
final class ExtensionBackend: NSObject, FilterBackend {
    var onEvents: (([FlowEvent]) -> Void)?
    /// Called when the filter asks what to do with a flow. The app answers through `resolve`.
    var onDecisionRequest: ((Flow) -> Void)?
    var onSync: ((SyncState) -> Void)?

    private var connection: NSXPCConnection?
    private var config = FilterConfig()
    private var blocklists: [Blocklist] = []
    private var isRunning = false
    private var replies: [UUID: @Sendable (String) -> Void] = [:]
    private let receiver = Receiver()
    private var sync = SyncState.idle
    /// Identifies the latest change sent, so an answer to an older one is ignored.
    private var sendCount = 0
    private static let answerLimit: Duration = .seconds(5)

    func start() {
        isRunning = true
        receiver.owner = self
        connect()
    }

    func stop() {
        isRunning = false
        connection?.invalidate()
        connection = nil
        for reply in replies.values { reply("") }
        replies.removeAll()
        sendCount += 1
        report(.idle)
    }

    private func connect() {
        guard isRunning, connection == nil,
              let name = Bundle.main.object(forInfoDictionaryKey: Identifiers.machServiceKey) as? String else { return }
        let connection = NSXPCConnection(machServiceName: name, options: [])
        connection.remoteObjectInterface = NSXPCInterface(with: FilterProviderIPC.self)
        connection.exportedInterface = NSXPCInterface(with: FilterAppIPC.self)
        connection.exportedObject = receiver
        connection.invalidationHandler = { [weak self] in
            Task { @MainActor in self?.connectionLost() }
        }
        connection.interruptionHandler = connection.invalidationHandler
        connection.resume()
        self.connection = connection

        proxy()?.register { [weak self] accepted in
            guard accepted else { return }
            Task { @MainActor in self?.pushAll() }
        }
    }

    private func connectionLost() {
        connection?.invalidate()
        connection = nil
        // Whatever was waiting has been answered by the filter with the default; say so, or the alerts never leave.
        let abandoned = replies.keys.map {
            FlowEvent.decided(id: $0, state: config.defaultAction == .allow ? .allowed : .blocked, reason: .alertTimeout, ruleID: nil)
        }
        replies.removeAll()
        if !abandoned.isEmpty { onEvents?(abandoned) }
        guard isRunning else { return }
        // Until the link is back, nothing the user changes reaches the filter.
        sendCount += 1
        report(.failed)
        // The extension may be restarting; try again shortly.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.connect()
        }
    }

    private func proxy(onError: (@Sendable () -> Void)? = nil) -> FilterProviderIPC? {
        connection?.remoteObjectProxyWithErrorHandler { _ in onError?() } as? FilterProviderIPC
    }

    private func pushAll() {
        sendConfig()
        sendBlocklists()
    }

    /// A list that does not arrive leaves the filter on the old one, which counts as out of step.
    private func sendBlocklists() {
        let failed: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.report(.failed) }
        }
        guard let proxy = proxy(onError: failed) else { return report(.failed) }
        proxy.updateBlocklists(IPCCoding.encode(blocklists)) { accepted in
            if !accepted { failed() }
        }
    }

    private func report(_ state: SyncState) {
        guard sync != state else { return }
        sync = state
        onSync?(state)
    }

    /// Sends the rules and follows the answer: confirmed, refused, or nothing within the limit.
    private func sendConfig() {
        sendCount += 1
        let sent = sendCount
        let failed: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self, sent == self.sendCount else { return }
                self.report(.failed)
            }
        }
        guard let proxy = proxy(onError: failed) else { return report(.failed) }
        report(.applying)
        proxy.updateConfig(IPCCoding.encode(config)) { [weak self] accepted in
            Task { @MainActor in
                guard let self, sent == self.sendCount else { return }
                self.report(accepted ? .applied(Date()) : .failed)
            }
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.answerLimit)
            guard let self, sent == self.sendCount, self.sync == .applying else { return }
            self.report(.failed)
        }
    }

    func apply(config: FilterConfig) {
        self.config = config
        guard isRunning else { return }
        sendConfig()
    }

    func apply(blocklists: [Blocklist]) {
        self.blocklists = blocklists
        guard isRunning else { return }
        sendBlocklists()
    }

    func status() async -> FilterStatus? {
        guard connection != nil else { return nil }
        return await withCheckedContinuation { continuation in
            let once = OneAnswer(continuation)
            guard let proxy = proxy(onError: { once.give(nil) }) else { return once.give(nil) }
            proxy.status { data in once.give(IPCCoding.decode(FilterStatus.self, from: data)) }
            Task {
                try? await Task.sleep(for: Self.answerLimit)
                once.give(nil)
            }
        }
    }

    func resolve(flowID: UUID, action: RuleAction) {
        replies.removeValue(forKey: flowID)?(action.rawValue)
    }

    func appDidQuit(_ appKey: String) {
        proxy()?.appDidQuit(appKey)
    }

    fileprivate func received(events: [FlowEvent]) {
        for case .decided(let id, _, _, _) in events { replies.removeValue(forKey: id) }
        onEvents?(events)
    }

    fileprivate func received(request flow: Flow, reply: @escaping @Sendable (String) -> Void) {
        replies[flow.id] = reply
        onDecisionRequest?(flow)
    }
}

/// Resumes a continuation exactly once, whichever of the answer, the error or the time limit comes first.
private final class OneAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<FilterStatus?, Never>?

    init(_ continuation: CheckedContinuation<FilterStatus?, Never>) {
        self.continuation = continuation
    }

    func give(_ status: FilterStatus?) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: status)
    }
}

/// The object the extension calls. It only decodes and hands over to the main actor.
private final class Receiver: NSObject, FilterAppIPC, @unchecked Sendable {
    @MainActor weak var owner: ExtensionBackend?

    func flowEvents(_ data: Data) {
        guard let events = IPCCoding.decode([FlowEvent].self, from: data) else { return }
        Task { @MainActor in owner?.received(events: events) }
    }

    func requestDecision(_ data: Data, reply: @escaping @Sendable (String) -> Void) {
        guard let flow = IPCCoding.decode(Flow.self, from: data) else { return reply("") }
        Task { @MainActor in
            guard let owner else { return reply("") }
            owner.received(request: flow, reply: reply)
        }
    }
}
