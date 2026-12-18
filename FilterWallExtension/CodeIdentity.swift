import Foundation
import Security

/// Works out which program owns a connection from the audit token the system attaches to it.
final class CodeIdentityResolver: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [Data: AppIdentity] = [:]

    static let unknown = AppIdentity(signingID: "unknown", name: "Unknown process", path: nil, isSigned: false)

    func identity(for auditToken: Data?) -> AppIdentity {
        guard let auditToken else { return Self.unknown }
        lock.lock()
        if let cached = cache[auditToken] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved = resolve(auditToken)
        lock.lock()
        if cache.count > 1024 { cache.removeAll(keepingCapacity: true) }
        cache[auditToken] = resolved
        lock.unlock()
        return resolved
    }

    private func resolve(_ auditToken: Data) -> AppIdentity {
        var code: SecCode?
        let attributes = [kSecGuestAttributeAudit: auditToken] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code else {
            return Self.unknown
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else {
            return Self.unknown
        }

        var pathURL: CFURL?
        SecCodeCopyPath(staticCode, [], &pathURL)
        let path = (pathURL as URL?)?.path

        var information: CFDictionary?
        SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
        let info = information as? [String: Any] ?? [:]
        let signingID = info[kSecCodeInfoIdentifier as String] as? String
        let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String
        // The running code must still match its signature; otherwise it is treated as unsigned.
        // A signature only counts when it names who signed: a team, or Apple itself. Anyone can
        // make an ad-hoc signature with any identifier, so that kind is keyed by path like unsigned code.
        let hasTeam = !(teamID ?? "").isEmpty
        let isValid = signingID != nil && SecCodeCheckValidity(code, [], nil) == errSecSuccess
            && (hasTeam || Self.isSignedByApple(code))

        let name = Self.displayName(path: path, fallback: signingID)
        if isValid, let signingID {
            return AppIdentity(signingID: signingID, teamID: teamID, name: name, path: path, isSigned: true)
        }
        return AppIdentity(signingID: signingID ?? path ?? "unknown", teamID: nil, name: name, path: path, isSigned: false)
    }

    private static func isSignedByApple(_ code: SecCode) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString("anchor apple" as CFString, [], &requirement) == errSecSuccess, let requirement else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    /// The enclosing app bundle's name when there is one, otherwise the executable's name.
    static func displayName(path: String?, fallback: String?) -> String {
        guard let path else { return fallback ?? unknown.name }
        var url = URL(fileURLWithPath: path)
        var outermostApp: URL?
        while url.path != "/" {
            if url.pathExtension == "app" { outermostApp = url }
            url.deleteLastPathComponent()
        }
        if let outermostApp { return outermostApp.deletingPathExtension().lastPathComponent }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    /// The team that signed this extension, used to check who connects to it.
    static func ownTeamID() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var information: CFDictionary?
        SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
        return (information as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
