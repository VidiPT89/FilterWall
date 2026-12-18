import Foundation

/// JSON files in one folder, always written atomically.
struct FileStore: Sendable {
    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    private func url(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Dates keep their full precision, so what is read back equals what was saved.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        JSONDecoder()
    }

    func save(_ value: some Encodable, as name: String) throws {
        try ensureDirectory()
        try Self.encoder().encode(value).write(to: url(name), options: .atomic)
    }

    func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? Self.decoder().decode(type, from: data)
    }

    func write(_ data: Data, as name: String) throws {
        try ensureDirectory()
        try data.write(to: url(name), options: .atomic)
    }

    func read(_ name: String) -> Data? {
        try? Data(contentsOf: url(name))
    }

    func append(_ data: Data, to name: String) throws {
        try ensureDirectory()
        let target = url(name)
        if let handle = try? FileHandle(forWritingTo: target) {
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: target, options: .atomic)
        }
    }

    /// Sets a file aside under another name, replacing an earlier copy.
    func keepCopy(of name: String, as copy: String) {
        try? FileManager.default.removeItem(at: url(copy))
        try? FileManager.default.copyItem(at: url(name), to: url(copy))
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: url(name))
    }

    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(name).path)
    }
}

extension JSONDecoder {
    func decodeOrNil<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        try? decode(type, from: data)
    }
}

/// The user's configuration as it is saved to disk.
struct SavedState: Codable, Equatable, Sendable {
    var profiles: [Profile] = Profile.defaults()
    var activeProfileID: UUID?
    var isSilent = false
    var isBlockAll = false
    var isPaused = false
    var alertTimeout: TimeInterval = 30
    /// How many connections each blocklist has blocked.
    var blocklistHits: [UUID: Int] = [:]
    /// When a timed pause ends. Optional so older files still load.
    var pausedUntil: Date?
    /// How often each rule decided a connection, and when it last did.
    var ruleUsage: [UUID: RuleUsage]?
    /// Watch only. Optional so older files still load.
    var isMonitoring: Bool?

    var activeProfile: Profile {
        get { profiles.first { $0.id == activeProfileID } ?? profiles.first ?? Profile(name: "Home", builtin: .home) }
        set {
            if let index = profiles.firstIndex(where: { $0.id == newValue.id }) {
                profiles[index] = newValue
            } else {
                profiles.append(newValue)
            }
        }
    }

    var config: FilterConfig {
        let profile = activeProfile
        return FilterConfig(rules: profile.rules, defaultAction: profile.defaultAction, isSilent: isSilent,
                            isBlockAll: isBlockAll, isPaused: isPaused, alertTimeout: alertTimeout, pausedUntil: pausedUntil,
                            isMonitoring: isMonitoring ?? false)
    }
}

struct RuleUsage: Codable, Equatable, Sendable {
    var count = 0
    var lastUsed: Date?
}

/// Rules and profiles as a portable file.
struct ExportBundle: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version = ExportBundle.currentVersion
    var exportedAt = Date()
    var profiles: [Profile]

    enum ImportError: Error, Equatable {
        case unreadable, unsupportedVersion(Int), empty
    }

    func data() throws -> Data {
        try FileStore.encoder().encode(self)
    }

    static func read(_ data: Data) throws -> ExportBundle {
        guard let bundle = try? FileStore.decoder().decode(ExportBundle.self, from: data) else { throw ImportError.unreadable }
        guard bundle.version <= currentVersion else { throw ImportError.unsupportedVersion(bundle.version) }
        guard !bundle.profiles.isEmpty else { throw ImportError.empty }
        return bundle
    }

    /// Merges imported profiles into the existing ones. A profile with a known id, or a built-in
    /// of the same kind, gains the rules it does not have yet; anything else is added.
    static func merge(_ imported: [Profile], into existing: inout [Profile]) -> (profiles: Int, rules: Int) {
        var addedProfiles = 0, addedRules = 0
        for profile in imported {
            let match = existing.firstIndex { $0.id == profile.id || ($0.builtin != nil && $0.builtin == profile.builtin) }
            if let match {
                let known = Set(existing[match].rules.map(\.id))
                let fresh = profile.rules.filter { !known.contains($0.id) }
                existing[match].rules.append(contentsOf: fresh)
                existing[match].defaultAction = profile.defaultAction
                addedRules += fresh.count
            } else {
                existing.append(profile)
                addedProfiles += 1
                addedRules += profile.rules.count
            }
        }
        return (addedProfiles, addedRules)
    }
}
