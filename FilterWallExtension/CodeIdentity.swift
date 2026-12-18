import Foundation
import Security

/// Works out which program owns a connection from the audit token the system attaches to it.
final class CodeIdentityResolver: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [Data: AppIdentity] = [:]

    static let unknown = AppIdentity(signingID: "unknown", name: "Unknown process", path: nil, isSigned: false)

    /// How often a step of telling who owns a connection failed, for the diagnostics report.
    private var misses: [String: Int] = [:]

    func identity(for auditToken: Data?) -> AppIdentity {
        guard let auditToken else {
            note("no token")
            return Self.unknown
        }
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

    func missCounts() -> [String: Int] {
        lock.lock()
        defer { lock.unlock() }
        return misses
    }

    private func note(_ miss: String) {
        lock.lock()
        misses[miss, default: 0] += 1
        lock.unlock()
    }

    private func resolve(_ auditToken: Data) -> AppIdentity {
        // The kernel knows where the program is even when this sandbox may not read the file.
        let processPath = Self.path(ofProcessWith: auditToken)
        var code: SecCode?
        let attributes = [kSecGuestAttributeAudit: auditToken] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code else {
            note("no code")
            return unsigned(path: processPath, signingID: nil)
        }
        // The copy on disk is the better source, but it cannot always be read from here
        // (a tool in the user's folder, say). The running code answers the same questions.
        var onDisk: SecStaticCode?
        if SecCodeCopyStaticCode(code, [], &onDisk) != errSecSuccess || onDisk == nil { note("not readable on disk") }
        let source = onDisk ?? unsafeBitCast(code, to: SecStaticCode.self)

        var pathURL: CFURL?
        SecCodeCopyPath(source, [], &pathURL)
        let path = (pathURL as URL?)?.path ?? processPath

        var information: CFDictionary?
        SecCodeCopySigningInformation(source, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
        let info = information as? [String: Any] ?? [:]
        let signingID = info[kSecCodeInfoIdentifier as String] as? String
        let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String
        // The running code must still match its signature; otherwise it is treated as unsigned.
        // A signature only counts when it names who signed: a team, or Apple itself. Anyone can
        // make an ad-hoc signature with any identifier, so that kind is keyed by path like unsigned code.
        let hasTeam = !(teamID ?? "").isEmpty
        let isValid = signingID != nil && SecCodeCheckValidity(code, [], nil) == errSecSuccess
            && (hasTeam || Self.isSignedByApple(code))

        if isValid, let signingID {
            let name = Self.displayName(path: path, fallback: signingID)
            return AppIdentity(signingID: signingID, teamID: teamID, name: name, path: path, isSigned: true)
        }
        return unsigned(path: path, signingID: signingID)
    }

    /// A program whose signature proves nothing: it is known by where it is.
    private func unsigned(path: String?, signingID: String?) -> AppIdentity {
        guard path != nil || signingID != nil else {
            note("no name")
            return Self.unknown
        }
        return AppIdentity(signingID: signingID ?? path ?? Self.unknown.signingID, teamID: nil,
                           name: Self.displayName(path: path, fallback: signingID), path: path, isSigned: false)
    }

    /// Where the process behind an audit token runs from, asked of the kernel by process number.
    static func path(ofProcessWith auditToken: Data) -> String? {
        guard auditToken.count == MemoryLayout<audit_token_t>.size else { return nil }
        // The sixth word of an audit token is the process number.
        let pid = auditToken.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 5 * MemoryLayout<UInt32>.size, as: UInt32.self) }
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(Int32(bitPattern: pid), &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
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
