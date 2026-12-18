import Foundation
import Observation

enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark
}

/// Launch arguments that change how the app starts.
enum LaunchOptions {
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    static let isUnitTesting = NSClassFromString("XCTestCase") != nil && !isUITesting
}

/// Simple preferences, saved as they change.
@MainActor
@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    var language: Language { didSet { defaults.set(language.rawValue, forKey: "language") } }
    var appearance: AppearanceMode { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var keepInMenuBar: Bool { didSet { defaults.set(keepInMenuBar, forKey: "keepInMenuBar") } }
    var showDockIcon: Bool { didSet { defaults.set(showDockIcon, forKey: "showDockIcon") } }
    var notifyBlocks: Bool { didSet { defaults.set(notifyBlocks, forKey: "notifyBlocks") } }
    var logMaxDays: Int { didSet { defaults.set(logMaxDays, forKey: "logMaxDays") } }
    var logMaxEntries: Int { didSet { defaults.set(logMaxEntries, forKey: "logMaxEntries") } }
    var hasCompletedSetup: Bool { didSet { defaults.set(hasCompletedSetup, forKey: "hasCompletedSetup") } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let systemLanguage = Language.matching(preferred: Locale.preferredLanguages)
        language = defaults.string(forKey: "language").flatMap(Language.init(rawValue:)) ?? systemLanguage
        appearance = defaults.string(forKey: "appearance").flatMap(AppearanceMode.init(rawValue:)) ?? .system
        keepInMenuBar = defaults.object(forKey: "keepInMenuBar") as? Bool ?? true
        showDockIcon = defaults.object(forKey: "showDockIcon") as? Bool ?? true
        notifyBlocks = defaults.bool(forKey: "notifyBlocks")
        logMaxDays = defaults.object(forKey: "logMaxDays") as? Int ?? 7
        logMaxEntries = defaults.object(forKey: "logMaxEntries") as? Int ?? LogStore.defaultMaxEntries
        hasCompletedSetup = defaults.bool(forKey: "hasCompletedSetup")
    }

    /// A clean, separate set of defaults for UI tests, always in English.
    static func forUITesting() -> Preferences {
        let suite = "dev.ividi.FilterWall.uitests"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let preferences = Preferences(defaults: defaults)
        preferences.language = .en
        preferences.hasCompletedSetup = true
        preferences.showDockIcon = true
        return preferences
    }
}

/// Where the app keeps its files.
enum Storage {
    /// The App Group container when the build is signed for it, otherwise Application Support.
    static func baseDirectory() -> URL {
        let group = Bundle.main.object(forInfoDictionaryKey: Identifiers.appGroupKey) as? String ?? ""
        // A signed build carries the team prefix; without it there is no container to use.
        if group != Identifiers.appBundleID, !group.isEmpty,
           let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            return container.appendingPathComponent("FilterWall", isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return support.appendingPathComponent("FilterWall", isDirectory: true)
    }

    static func store(for mode: AppModel.Mode) -> FileStore {
        if LaunchOptions.isUITesting || LaunchOptions.isUnitTesting {
            let directory = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("FilterWall-tests-\(ProcessInfo.processInfo.processIdentifier)-\(mode.rawValue)")
            return FileStore(directory: directory)
        }
        return FileStore(directory: baseDirectory().appendingPathComponent(mode == .demo ? "Demo" : "Live", isDirectory: true))
    }
}
