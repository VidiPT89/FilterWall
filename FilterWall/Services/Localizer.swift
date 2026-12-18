import Foundation
import Observation

/// Holds the language in use. Views read text through it, so switching updates everything at once.
@MainActor
@Observable
final class Localizer {
    static let shared = Localizer()

    var language: Language = .en

    var locale: Locale { Locale(identifier: language.localeIdentifier) }
}

extension L {
    /// The text in the current language.
    @MainActor var t: String {
        Strings.text(self, Localizer.shared.language)
    }

    /// The text in the current language, with its placeholders filled in.
    @MainActor func f(_ arguments: CVarArg...) -> String {
        String(format: Strings.text(self, Localizer.shared.language), locale: Localizer.shared.locale, arguments: arguments)
    }
}

extension FlowState {
    @MainActor var label: String {
        switch self {
        case .allowed: L.stateAllowed.t
        case .blocked: L.stateBlocked.t
        case .pending: L.statePending.t
        }
    }
}

extension RuleAction {
    @MainActor var label: String { self == .allow ? L.actionAllow.t : L.actionBlock.t }
}

extension FlowDirection {
    @MainActor var label: String { self == .outbound ? L.directionOutbound.t : L.directionInbound.t }
    var symbol: String { self == .outbound ? "arrow.up.right" : "arrow.down.left" }
}

extension TransportProtocol {
    var label: String {
        switch self {
        case .tcp: "TCP"
        case .udp: "UDP"
        case .other: "IP"
        }
    }
}

extension VerdictReason {
    @MainActor var label: String {
        switch self {
        case .rule: L.reasonRule.t
        case .blocklist: L.reasonBlocklist.t
        case .blockAll: L.reasonBlockAll.t
        case .defaultAction: L.reasonDefault.t
        case .userDecision: L.reasonUser.t
        case .alertTimeout: L.reasonTimeout.t
        case .paused: L.reasonPaused.t
        case .system: L.reasonSystem.t
        case .failOpen: L.reasonFailOpen.t
        case .pending: L.reasonPending.t
        case .monitoring: L.reasonMonitoring.t
        }
    }
}

extension Profile {
    @MainActor var displayName: String {
        switch builtin {
        case .home: L.profileHome.t
        case .work: L.profileWork.t
        case .publicWiFi: L.profilePublic.t
        case nil: name
        }
    }

    var symbol: String {
        switch builtin {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        case .publicWiFi: "wifi"
        case nil: "person.crop.square.fill"
        }
    }
}

@MainActor
enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteFormat.string(value, decimalSeparator: Localizer.shared.locale.decimalSeparator ?? ".")
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        bytes(Int64(bytesPerSecond)) + "/s"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        if total < 60 { return "\(total) s" }
        if total < 3600 { return "\(total / 60) min \(total % 60) s" }
        return "\(total / 3600) h \(total % 3600 / 60) min"
    }

    /// Minutes and seconds left, as on a timer: "4:05".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return total >= 3600 ? String(format: "%d:%02d:%02d", total / 3600, total % 3600 / 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: Localizer.shared.locale))
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .standard, locale: Localizer.shared.locale))
    }

    static func count(_ value: Int) -> String {
        value.formatted(.number.locale(Localizer.shared.locale))
    }
}

/// Describes a rule in everyday language, for lists and the editor preview.
@MainActor
enum RuleText {
    static func sentence(_ rule: Rule) -> String {
        let app = rule.app?.name ?? L.ruleAnyApp.t
        var text = (rule.action == .allow ? L.ruleSentenceAllow : L.ruleSentenceBlock).f(app, destination(rule))
        if let ports = rule.ports {
            text += " " + (ports.isSingle ? L.ruleSentencePort : L.ruleSentencePorts).f(ports.text)
        }
        if let proto = rule.proto { text += " " + L.ruleSentenceProtocol.f(proto.label) }
        return text
    }

    static func destination(_ rule: Rule) -> String {
        let incoming = rule.direction == .inbound
        switch rule.target {
        case .any:
            switch rule.direction {
            case .inbound: return L.ruleDestAnyInbound.t
            case .outbound: return L.ruleDestAnyOutbound.t
            case nil: return L.ruleDestAny.t
            }
        case .host(let host): return (incoming ? L.ruleDestFrom : L.ruleDestTo).f(host)
        case .domain(let domain): return (incoming ? L.ruleDestFrom : L.ruleDestTo).f("*." + domain)
        case .addresses(let range): return (incoming ? L.ruleDestFrom : L.ruleDestTo).f(range)
        }
    }

    static func lifetime(_ lifetime: RuleLifetime) -> String {
        switch lifetime {
        case .forever: L.lifetimeForever.t
        case .once: L.lifetimeOnce.t
        case .untilQuit: L.lifetimeUntilQuit.t
        case .until(let date): L.lifetimeUntilDate.f(Format.dateTime(date))
        }
    }
}

/// What a connection seems to be, and what blocking it may cost, in everyday words.
@MainActor
enum InsightText {
    static func kind(of flow: Flow) -> ConnectionKind {
        ConnectionKind.classify(host: flow.host, address: flow.address, port: flow.port, proto: flow.proto, direction: flow.direction)
    }

    static func summary(_ kind: ConnectionKind) -> String {
        switch kind {
        case .web: L.kindWeb.t
        case .secureWeb: L.kindSecureWeb.t
        case .mail: L.kindMail.t
        case .nameLookup: L.kindNameLookup.t
        case .timeSync: L.kindTimeSync.t
        case .pushNotifications: L.kindPush.t
        case .fileSharing: L.kindFileSharing.t
        case .remoteLogin: L.kindRemoteLogin.t
        case .screenSharing: L.kindScreenSharing.t
        case .printing: L.kindPrinting.t
        case .calls: L.kindCalls.t
        case .localDiscovery: L.kindLocalDiscovery.t
        case .tracking: L.kindTracking.t
        case .softwareUpdate: L.kindSoftwareUpdate.t
        case .localNetwork: L.kindLocalNetwork.t
        case .incoming: L.kindIncoming.t
        case .unknown: L.kindUnknown.t
        }
    }

    static func cost(_ kind: ConnectionKind) -> String {
        switch kind {
        case .web, .secureWeb: L.costWeb.t
        case .mail: L.costMail.t
        case .nameLookup, .timeSync: L.costNameLookup.t
        case .pushNotifications: L.costPush.t
        case .fileSharing, .remoteLogin, .screenSharing, .printing, .localDiscovery, .localNetwork: L.costSharing.t
        case .calls: L.costCalls.t
        case .tracking: L.costTracking.t
        case .softwareUpdate: L.costUpdate.t
        case .incoming: L.costIncoming.t
        case .unknown: L.costUnknown.t
        }
    }

    static func symbol(_ kind: ConnectionKind) -> String {
        switch kind {
        case .web, .secureWeb: "globe"
        case .mail: "envelope.fill"
        case .nameLookup: "magnifyingglass"
        case .timeSync: "clock.fill"
        case .pushNotifications: "bell.fill"
        case .fileSharing: "externaldrive.connected.to.line.below.fill"
        case .remoteLogin: "terminal.fill"
        case .screenSharing: "rectangle.on.rectangle"
        case .printing: "printer.fill"
        case .calls: "phone.fill"
        case .localDiscovery, .localNetwork: "house.fill"
        case .tracking: "eye.fill"
        case .softwareUpdate: "arrow.down.circle.fill"
        case .incoming: "arrow.down.left.circle.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }
}
