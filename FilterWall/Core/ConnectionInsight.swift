import Foundation

/// A plain guess at what a connection is for, from its port, protocol and host name alone.
/// Everything is worked out on the Mac; nothing about the connection is looked up anywhere.
enum ConnectionKind: String, CaseIterable, Sendable {
    case web, secureWeb, mail, nameLookup, timeSync, pushNotifications, fileSharing, remoteLogin, screenSharing
    case printing, calls, localDiscovery, tracking, softwareUpdate, localNetwork, incoming, unknown

    static func classify(host: String?, address: String, port: Int, proto: TransportProtocol, direction: FlowDirection) -> ConnectionKind {
        let name = HostName.normalize(host ?? "")
        let labels = Set(name.split(whereSeparator: { $0 == "." || $0 == "-" }).map(String.init))

        // What the name says comes first: the same port carries very different things.
        if !labels.isDisjoint(with: trackingLabels) { return .tracking }
        if !labels.isDisjoint(with: updateLabels) { return .softwareUpdate }

        switch (port, proto) {
        case (5353, .udp), (1900, .udp), (5355, _): return .localDiscovery
        case (53, _), (853, _): return .nameLookup
        case (123, .udp): return .timeSync
        case (5223, .tcp), (5228...5230, .tcp), (2197, .tcp): return .pushNotifications
        case (25, .tcp), (465, .tcp), (587, .tcp), (110, .tcp), (995, .tcp), (143, .tcp), (993, .tcp): return .mail
        case (22, .tcp), (23, .tcp): return .remoteLogin
        case (5900...5902, _), (3389, _), (3283, _): return .screenSharing
        case (445, _), (139, _), (548, .tcp), (2049, _), (20...21, .tcp): return .fileSharing
        case (631, _), (9100, .tcp), (515, .tcp): return .printing
        case (3478...3481, _), (5060...5061, _), (19302...19309, .udp): return .calls
        default: break
        }
        if direction == .inbound { return .incoming }
        if let parsed = IPAddress(address), parsed.isPrivate, name.isEmpty || name.hasSuffix(".local") { return .localNetwork }
        switch port {
        case 443, 8443: return .secureWeb
        case 80, 8080, 8000: return .web
        default: return .unknown
        }
    }

    private static let trackingLabels: Set<String> = [
        "ads", "ad", "adservice", "adserver", "analytics", "telemetry", "metrics", "tracking", "tracker", "track", "pixel",
        "beacon", "stats", "crash", "crashlytics",
    ]
    private static let updateLabels: Set<String> = ["update", "updates", "swupdate", "swscan", "swcdn", "autoupdate", "downloads"]
}
