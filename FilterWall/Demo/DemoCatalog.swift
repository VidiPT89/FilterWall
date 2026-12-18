import SwiftUI

/// Invented apps and destinations for Demo mode. None of them exist.
enum DemoCatalog {
    struct Endpoint: Sendable {
        let host: String
        let port: Int
        let proto: TransportProtocol
        var direction: FlowDirection = .outbound
    }

    struct App: Sendable {
        let identity: AppIdentity
        let symbol: String
        let hue: Double
        let endpoints: [Endpoint]
        /// How often the app talks, relative to the others.
        let weight: Int
    }

    static let team = "DEMO000000"

    private static func app(_ name: String, _ id: String, _ symbol: String, hue: Double, weight: Int,
                            signed: Bool = true, _ endpoints: [Endpoint]) -> App {
        let identity = AppIdentity(signingID: "example.demo." + id, teamID: signed ? team : nil, name: name,
                                   path: signed ? nil : "/usr/local/bin/" + id, isSigned: signed)
        return App(identity: identity, symbol: symbol, hue: hue, endpoints: endpoints, weight: weight)
    }

    private static func tcp(_ host: String, _ port: Int = 443) -> Endpoint { Endpoint(host: host, port: port, proto: .tcp) }
    private static func udp(_ host: String, _ port: Int) -> Endpoint { Endpoint(host: host, port: port, proto: .udp) }

    static let apps: [App] = [
        app("Orbit Browser", "orbit", "globe", hue: 0.58, weight: 9, [
            tcp("www.fernfield.example"), tcp("cdn.fernfield.example"), tcp("news.harborline.example"),
            tcp("static.harborline.example"), tcp("video.tallpine.example"), udp("video.tallpine.example", 443),
            tcp("ads.adgrid.example"), tcp("pixel.trackly.example"),
        ]),
        app("Lumen Mail", "lumenmail", "envelope.fill", hue: 0.08, weight: 4, [
            tcp("imap.lumenmail.example", 993), tcp("smtp.lumenmail.example", 587), tcp("api.lumenmail.example"),
        ]),
        app("Tidecast", "tidecast", "music.note", hue: 0.83, weight: 5, [
            tcp("stream.tidecast.example"), tcp("art.tidecast.example"), tcp("metrics.tidecast.example"),
        ]),
        app("Harbor Sync", "harborsync", "arrow.triangle.2.circlepath", hue: 0.48, weight: 4, [
            tcp("sync.harborsync.example"), tcp("blocks.harborsync.example"), udp("lan.harborsync.example", 17500),
        ]),
        app("Pixelforge", "pixelforge", "paintbrush.pointed.fill", hue: 0.95, weight: 3, [
            tcp("assets.pixelforge.example"), tcp("license.pixelforge.example"), tcp("telemetry.pixelforge.example"),
        ]),
        app("Notewell", "notewell", "note.text", hue: 0.14, weight: 3, [
            tcp("sync.notewell.example"), tcp("attachments.notewell.example"),
        ]),
        app("Quill Chat", "quillchat", "bubble.left.and.bubble.right.fill", hue: 0.38, weight: 3, [
            tcp("gateway.quillchat.example"), udp("voice.quillchat.example", 3478), tcp("media.quillchat.example"),
        ]),
        app("Atlas Maps", "atlasmaps", "map.fill", hue: 0.30, weight: 2, [
            tcp("tiles.atlasmaps.example"), tcp("routes.atlasmaps.example"),
        ]),
        app("Ember Arcade", "emberarcade", "gamecontroller.fill", hue: 0.02, weight: 2, [
            udp("match.emberarcade.example", 27015), tcp("store.emberarcade.example"), tcp("ads.adgrid.example"),
        ]),
        app("Sprout Updater", "sproutupdater", "arrow.down.circle.fill", hue: 0.40, weight: 2, [
            tcp("updates.sprout.example"), tcp("downloads.sprout.example", 80),
        ]),
        app("Screen Share", "screenshare", "rectangle.on.rectangle", hue: 0.62, weight: 1, [
            Endpoint(host: "studio-mac.local.example", port: 5900, proto: .tcp, direction: .inbound),
        ]),
        app("render-helper", "render-helper", "terminal.fill", hue: 0.72, weight: 1, signed: false, [
            tcp("jobs.renderfarm.example", 8443), tcp("pixel.trackly.example"),
        ]),
    ]

    private static let byKey: [String: App] = Dictionary(uniqueKeysWithValues: apps.map { ($0.identity.key, $0) })

    static func isDemo(_ identity: AppIdentity) -> Bool {
        identity.signingID.hasPrefix("example.demo.")
    }

    static func style(for identity: AppIdentity) -> (symbol: String, color: Color)? {
        guard isDemo(identity) else { return nil }
        guard let app = byKey[identity.key] else { return ("app.fill", Theme.inactive) }
        return (app.symbol, Color(hue: app.hue, saturation: 0.62, brightness: 0.82))
    }

    static func identity(_ id: String) -> AppIdentity {
        apps.first { $0.identity.signingID == "example.demo." + id }!.identity
    }

    /// A stable made-up address for a host name, in a documentation range.
    static func address(for host: String) -> String {
        var hash: UInt32 = 2_166_136_261
        for byte in host.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        let block = ["192.0.2", "198.51.100", "203.0.113"][Int(hash % 3)]
        return "\(block).\(1 + (hash >> 8) % 253)"
    }

    /// The rules a fresh demo starts with, so the lists are not empty.
    static func seedRules() -> [Rule] {
        [
            Rule(app: identity("orbit"), action: .allow),
            Rule(app: nil, action: .block, target: .domain("adgrid.example")),
            Rule(app: nil, action: .block, target: .domain("trackly.example")),
            Rule(app: identity("lumenmail"), action: .allow, target: .domain("lumenmail.example")),
            Rule(app: identity("tidecast"), action: .allow),
            Rule(app: identity("tidecast"), action: .block, target: .host("metrics.tidecast.example")),
            Rule(app: identity("harborsync"), action: .allow),
            Rule(app: identity("pixelforge"), action: .allow, target: .domain("pixelforge.example")),
            Rule(app: identity("pixelforge"), action: .block, target: .host("telemetry.pixelforge.example"), ports: PortRange(443)),
            Rule(app: identity("notewell"), action: .allow, target: .domain("notewell.example"), proto: .tcp),
            Rule(app: identity("sproutupdater"), action: .allow, target: .any, ports: PortRange(443), direction: .outbound),
        ]
    }
}

/// A small, seedable random source so UI tests see the same traffic every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Seeded when scripted, the system generator otherwise.
struct DemoRandom: RandomNumberGenerator {
    private var seeded: SeededGenerator?
    private var system = SystemRandomNumberGenerator()

    init(seeded: Bool) {
        self.seeded = seeded ? SeededGenerator(seed: 42) : nil
    }

    mutating func next() -> UInt64 {
        seeded?.next() ?? system.next()
    }
}
