import Foundation

/// Whether the last change to the rules has reached the filter.
enum SyncState: Equatable, Sendable {
    case idle
    case applying
    case applied(Date)
    case failed
}

/// Whatever produces flows: the system extension, or the simulator in Demo mode.
@MainActor
protocol FilterBackend: AnyObject {
    var onEvents: (([FlowEvent]) -> Void)? { get set }
    /// Called whenever a change to the rules is sent, confirmed or lost.
    var onSync: ((SyncState) -> Void)? { get set }
    func start()
    func stop()
    func apply(config: FilterConfig)
    func apply(blocklists: [Blocklist])
    /// Answers a flow that is waiting for the user.
    func resolve(flowID: UUID, action: RuleAction)
    func appDidQuit(_ appKey: String)
    /// Asks the filter what it has loaded. `nil` when it does not answer.
    func status() async -> FilterStatus?
}
