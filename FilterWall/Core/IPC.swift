import Foundation

/// Calls the app makes on the filter extension. Payloads are JSON-encoded Core types.
@objc protocol FilterProviderIPC {
    /// Announces the app; the filter starts sending events to this connection.
    func register(reply: @escaping @Sendable (Bool) -> Void)
    /// A `FilterConfig`.
    func updateConfig(_ data: Data, reply: @escaping @Sendable (Bool) -> Void)
    /// An array of `Blocklist`.
    func updateBlocklists(_ data: Data, reply: @escaping @Sendable (Bool) -> Void)
    /// Removes "until quit" rules for an app that has quit.
    func appDidQuit(_ appKey: String)
}

/// Calls the filter extension makes on the app.
@objc protocol FilterAppIPC {
    /// An array of `FlowEvent`.
    func flowEvents(_ data: Data)
    /// A pending `Flow` that needs the user. Reply "allow" or "block", or an empty string to give up.
    func requestDecision(_ data: Data, reply: @escaping @Sendable (String) -> Void)
}

enum IPCCoding {
    static func encode(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return (try? encoder.encode(value)) ?? Data()
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: data)
    }
}

enum Identifiers {
    static let appBundleID = "dev.ividi.FilterWall"
    static let extensionBundleID = "dev.ividi.FilterWall.Extension"
    /// Info.plist key holding the Mach service name, which carries the team prefix.
    static let machServiceKey = "FWMachServiceName"
    /// Info.plist key holding the App Group identifier, which carries the team prefix.
    static let appGroupKey = "FWAppGroup"
}
