import Network
@preconcurrency import NetworkExtension

/// The content filter the system loads. It hands every new flow to `FilterCore`.
final class FilterDataProvider: NEFilterDataProvider {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        // Ask to see every flow, in both directions; the rule engine does the deciding.
        let everything: NENetworkRule
        if #available(macOS 15.0, *) {
            everything = NENetworkRule(remoteNetworkEndpoint: nil, remotePrefix: 0, localNetworkEndpoint: nil, localPrefix: 0,
                                       protocol: .any, direction: .any)
        } else {
            everything = NENetworkRule(__remoteNetwork: nil, remotePrefix: 0, localNetwork: nil, localPrefix: 0,
                                       protocol: .any, direction: .any)
        }
        let settings = NEFilterSettings(rules: [NEFilterRule(networkRule: everything, action: .filterData)],
                                        defaultAction: .allow)
        FilterCore.shared.attach(self)
        nonisolated(unsafe) let completion = completionHandler
        apply(settings) { error in completion(error) }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        FilterCore.shared.detach()
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        FilterCore.shared.handle(flow)
    }

    override func handle(_ report: NEFilterReport) {
        FilterCore.shared.handle(report)
    }
}
