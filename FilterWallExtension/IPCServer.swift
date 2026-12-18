import Foundation
import os

/// Listens on the extension's Mach service and accepts only the FilterWall app.
final class IPCServer: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    static let shared = IPCServer()

    private var listener: NSXPCListener?
    private let log = Logger(subsystem: Identifiers.extensionBundleID, category: "ipc")

    func start() {
        guard let name = Bundle.main.object(forInfoDictionaryKey: Identifiers.machServiceKey) as? String else {
            log.error("No Mach service name in Info.plist")
            return
        }
        let listener = NSXPCListener(machServiceName: name)
        listener.delegate = self
        listener.resume()
        self.listener = listener
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Only the app, signed by the same team as this extension, may talk to the filter.
        guard let team = CodeIdentityResolver.ownTeamID() else {
            log.error("Extension has no team identifier; refusing connection")
            return false
        }
        let requirement = "anchor apple generic and identifier \"\(Identifiers.appBundleID)\""
            + " and certificate leaf[subject.OU] = \"\(team)\""
        connection.setCodeSigningRequirement(requirement)
        connection.exportedInterface = NSXPCInterface(with: FilterProviderIPC.self)
        connection.exportedObject = IPCEndpoint(connection: connection)
        connection.remoteObjectInterface = NSXPCInterface(with: FilterAppIPC.self)
        connection.invalidationHandler = { [weak connection] in
            if let connection { FilterCore.shared.clearAppConnection(ifMatches: connection) }
        }
        connection.interruptionHandler = connection.invalidationHandler
        connection.resume()
        return true
    }
}

private final class IPCEndpoint: NSObject, FilterProviderIPC, @unchecked Sendable {
    private weak var connection: NSXPCConnection?

    init(connection: NSXPCConnection) {
        self.connection = connection
    }

    func register(reply: @escaping @Sendable (Bool) -> Void) {
        FilterCore.shared.setAppConnection(connection)
        reply(true)
    }

    func updateConfig(_ data: Data, reply: @escaping @Sendable (Bool) -> Void) {
        guard let config = IPCCoding.decode(FilterConfig.self, from: data) else { return reply(false) }
        FilterCore.shared.update(config: config)
        reply(true)
    }

    func updateBlocklists(_ data: Data, reply: @escaping @Sendable (Bool) -> Void) {
        guard let lists = IPCCoding.decode([Blocklist].self, from: data) else { return reply(false) }
        FilterCore.shared.update(blocklists: lists)
        reply(true)
    }

    func appDidQuit(_ appKey: String) {
        FilterCore.shared.appDidQuit(appKey)
    }

    func status(reply: @escaping @Sendable (Data) -> Void) {
        reply(IPCCoding.encode(FilterCore.shared.status()))
    }
}
