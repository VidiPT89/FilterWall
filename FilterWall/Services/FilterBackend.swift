import Foundation

/// Whatever produces flows: the system extension, or the simulator in Demo mode.
@MainActor
protocol FilterBackend: AnyObject {
    var onEvents: (([FlowEvent]) -> Void)? { get set }
    func start()
    func stop()
    func apply(config: FilterConfig)
    func apply(blocklists: [Blocklist])
    /// Answers a flow that is waiting for the user.
    func resolve(flowID: UUID, action: RuleAction)
    func appDidQuit(_ appKey: String)
}
