import Foundation

/// Talks to the filter extension over XPC and keeps the connection alive.
@MainActor
final class ExtensionBackend: NSObject, FilterBackend {
    var onEvents: (([FlowEvent]) -> Void)?
    /// Called when the filter asks what to do with a flow. The app answers through `resolve`.
    var onDecisionRequest: ((Flow) -> Void)?

    private var connection: NSXPCConnection?
    private var config = FilterConfig()
    private var blocklists: [Blocklist] = []
    private var isRunning = false
    private var replies: [UUID: @Sendable (String) -> Void] = [:]
    private let receiver = Receiver()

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
        replies.removeAll()
        guard isRunning else { return }
        // The extension may be restarting; try again shortly.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.connect()
        }
    }

    private func proxy() -> FilterProviderIPC? {
        connection?.remoteObjectProxyWithErrorHandler { _ in } as? FilterProviderIPC
    }

    private func pushAll() {
        proxy()?.updateConfig(IPCCoding.encode(config)) { _ in }
        proxy()?.updateBlocklists(IPCCoding.encode(blocklists)) { _ in }
    }

    func apply(config: FilterConfig) {
        self.config = config
        proxy()?.updateConfig(IPCCoding.encode(config)) { _ in }
    }

    func apply(blocklists: [Blocklist]) {
        self.blocklists = blocklists
        proxy()?.updateBlocklists(IPCCoding.encode(blocklists)) { _ in }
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
