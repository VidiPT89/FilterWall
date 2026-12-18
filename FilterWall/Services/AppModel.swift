import AppKit
import Observation
import SwiftUI

/// How long an answer to an alert should last.
enum AlertDuration: String, CaseIterable, Sendable {
    case once, minutes15, hour, untilQuit, forever

    func lifetime(from now: Date) -> RuleLifetime? {
        switch self {
        case .once: nil
        case .minutes15: .until(now.addingTimeInterval(15 * 60))
        case .hour: .until(now.addingTimeInterval(3600))
        case .untilQuit: .untilQuit
        case .forever: .forever
        }
    }
}

/// How long a pause of the protection lasts.
enum PauseLength: Int, CaseIterable, Sendable {
    case minutes5 = 300, minutes15 = 900, hour = 3600, untilResumed = 0
}

/// What an answer to an alert should cover.
enum AlertScope: String, CaseIterable, Sendable {
    case anyDestination, domain, hostAndPort
}

/// The state of the whole app: what the filter is doing, what the user configured and what is on screen.
@MainActor
@Observable
final class AppModel {
    enum Mode: String, Sendable {
        case demo, live
    }

    enum Section: String, CaseIterable, Identifiable, Sendable {
        case dashboard, connections, apps, rules, log, blocklists

        var id: String { rawValue }
    }

    enum Protection: Equatable {
        case protected, paused, blockAll
    }

    let preferences: Preferences
    let extensionManager = ExtensionManager()

    private(set) var mode: Mode = .demo
    private(set) var saved = SavedState()
    private(set) var blocklists: [Blocklist] = []
    /// Recent connections, oldest first.
    private(set) var flows: [Flow] = []
    private(set) var log = LogStore()
    private(set) var stats = TrafficStats()
    /// Connections waiting for the user, oldest first.
    private(set) var alerts: [Flow] = []
    /// Advances once a second, for durations and rates.
    private(set) var now = Date()

    var section: Section = .dashboard
    var selectedFlowID: UUID?
    /// Set from the network view to narrow the connection list to one app.
    var focusedAppKey: String?
    var ruleDraft: RuleDraft?
    var isIntroVisible = false
    var isSetupVisible = false
    /// Bumped by the Find command so the visible list focuses its search field.
    var searchRequest = 0
    var notice: Notice?

    struct Notice: Equatable, Identifiable {
        let id = UUID()
        var text: String
        var isError = false
        /// Offers to bring back the rules that were just deleted.
        var canUndo = false
    }

    /// The connection being tried out in the rule tester, when its sheet is open.
    var isTestingRules = false
    /// Set by the dashboard so the log opens on the connections to review.
    var logShowsReview = false

    @ObservationIgnored var onAlertsChanged: (() -> Void)?
    @ObservationIgnored private var backend: any FilterBackend
    @ObservationIgnored private var store: FileStore
    @ObservationIgnored private var flowIndex: [UUID: Int] = [:]
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var seconds = 0
    @ObservationIgnored private let notifier = BlockNotifier()
    @ObservationIgnored private var quitObserver: NSObjectProtocol?
    @ObservationIgnored private var deletedRules: [(index: Int, rule: Rule)] = []
    @ObservationIgnored private var usageIsDirty = false

    private static let stateFile = "state.json"
    private static let blocklistsFile = "blocklists.json"
    private static let statsFile = "stats.json"
    private static let logFile = "log.ndjson"
    private static let maxFlows = 3000

    @ObservationIgnored private let makeStore: (Mode) -> FileStore
    @ObservationIgnored private let makeBackend: @MainActor (Mode) -> any FilterBackend

    /// The store and backend can be replaced, which is how the tests drive the model.
    init(preferences: Preferences,
         makeStore: @escaping (Mode) -> FileStore = Storage.store(for:),
         makeBackend: @escaping @MainActor (Mode) -> any FilterBackend = AppModel.defaultBackend) {
        self.preferences = preferences
        self.makeStore = makeStore
        self.makeBackend = makeBackend
        store = makeStore(.demo)
        backend = makeBackend(.demo)
        Localizer.shared.language = preferences.language
        isIntroVisible = !LaunchOptions.isUITesting && !LaunchOptions.isUnitTesting
        isSetupVisible = !preferences.hasCompletedSetup
    }

    static func defaultBackend(for mode: Mode) -> any FilterBackend {
        mode == .live ? ExtensionBackend() : DemoBackend(scripted: LaunchOptions.isUITesting)
    }

    // MARK: Lifecycle

    func start() {
        load(.demo)
        startBackend()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.everySecond() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        quitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bundleID = app?.bundleIdentifier else { return }
            MainActor.assumeIsolated { self?.appDidQuit(bundleID: bundleID) }
        }

        extensionManager.onStatusChange = { [weak self] status in
            guard let self else { return }
            if status == .active {
                switchMode(.live)
            } else if mode == .live {
                switchMode(.demo)
            }
        }
        extensionManager.start()
    }

    func shutdown() {
        timer?.invalidate()
        backend.stop()
        saveNow()
    }

    var isDemo: Bool { mode == .demo }

    private func switchMode(_ new: Mode) {
        guard new != mode else { return }
        backend.stop()
        saveNow()
        load(new)
        backend = makeBackend(new)
        startBackend()
    }

    private func startBackend() {
        backend.onEvents = { [weak self] events in self?.apply(events) }
        backend.apply(config: saved.config)
        backend.apply(blocklists: blocklists)
        backend.start()
    }

    private func load(_ mode: Mode) {
        self.mode = mode
        store = makeStore(mode)
        flows = []
        flowIndex = [:]
        alerts = []
        selectedFlowID = nil
        focusedAppKey = nil
        onAlertsChanged?()

        if let state = store.load(SavedState.self, from: Self.stateFile) {
            saved = state
        } else {
            saved = SavedState()
            if mode == .demo { saved.profiles[0].rules = DemoCatalog.seedRules() }
        }
        if saved.activeProfileID == nil { saved.activeProfileID = saved.profiles.first?.id }
        blocklists = store.load([Blocklist].self, from: Self.blocklistsFile) ?? []

        let maxAge = TimeInterval(preferences.logMaxDays) * 24 * 3600
        if mode == .live {
            // Only real traffic is ever written to disk.
            stats = store.load(TrafficStats.self, from: Self.statsFile) ?? TrafficStats()
            let entries = store.read(Self.logFile).map(LogStore.decodeLines) ?? []
            log = LogStore(entries: entries, maxEntries: preferences.logMaxEntries, maxAge: maxAge)
            if log.trim(now: Date()) { rewriteLog() }
        } else {
            stats = TrafficStats()
            log = LogStore(maxEntries: preferences.logMaxEntries, maxAge: maxAge)
        }
    }

    // MARK: Saving

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func saveNow() {
        saveTask?.cancel()
        do {
            try store.save(saved, as: Self.stateFile)
            try store.save(blocklists, as: Self.blocklistsFile)
            if mode == .live { try store.save(stats, as: Self.statsFile) }
        } catch {
            notice = Notice(text: L.errorSaving.t, isError: true)
        }
    }

    private func rewriteLog() {
        guard mode == .live else { return }
        try? store.write(LogStore.encodeLines(log.entries), as: Self.logFile)
    }

    private func persist(_ entry: LogEntry) {
        guard mode == .live else { return }
        try? store.append(LogStore.encodeLines([entry]), to: Self.logFile)
    }

    private func configDidChange() {
        backend.apply(config: saved.config)
        scheduleSave()
    }

    // MARK: Events from the filter

    private func apply(_ events: [FlowEvent]) {
        let date = Date()
        var alertsChanged = false
        for event in events {
            switch event {
            case .opened(let flow, let consumedRule):
                flowIndex[flow.id] = flows.count
                flows.append(flow)
                if let consumedRule {
                    saved.activeProfile.rules.removeAll { $0.id == consumedRule }
                    scheduleSave()
                }
                if flow.state == .pending {
                    alerts.append(flow)
                    alertsChanged = true
                } else {
                    record(flow, at: date)
                }
            case .decided(let id, let state, let reason, let ruleID):
                if alerts.contains(where: { $0.id == id }) {
                    alerts.removeAll { $0.id == id }
                    alertsChanged = true
                }
                guard let index = flowIndex[id] else { continue }
                flows[index].state = state
                flows[index].reason = reason
                flows[index].ruleID = ruleID
                if state == .blocked { flows[index].endedAt = date }
                record(flows[index], at: date)
            case .traffic(let id, let bytesIn, let bytesOut):
                update(id, bytesIn: bytesIn, bytesOut: bytesOut, closedAt: nil, at: date)
            case .closed(let id, let bytesIn, let bytesOut, let closedAt):
                update(id, bytesIn: bytesIn, bytesOut: bytesOut, closedAt: closedAt, at: date)
            }
        }
        if flows.count > Self.maxFlows { trimFlows() }
        if alertsChanged { onAlertsChanged?() }
    }

    private func record(_ flow: Flow, at date: Date) {
        let isBlocked = flow.state == .blocked
        stats.record(at: date, allowed: isBlocked ? 0 : 1, blocked: isBlocked ? 1 : 0)
        let entry = LogEntry(flow: flow, now: date)
        log.append(entry)
        if let ruleID = flow.ruleID {
            var usage = saved.ruleUsage?[ruleID] ?? RuleUsage()
            usage.count += 1
            usage.lastUsed = date
            saved.ruleUsage = (saved.ruleUsage ?? [:]).merging([ruleID: usage]) { _, new in new }
            usageIsDirty = true
        }
        guard isBlocked else { return }
        persist(entry)
        if let list = flow.blocklistID {
            saved.blocklistHits[list, default: 0] += 1
            scheduleSave()
        }
        if preferences.notifyBlocks, flow.reason != .blockAll, !LaunchOptions.isUITesting { notifier.blocked(flow) }
    }

    private func update(_ id: UUID, bytesIn: Int64, bytesOut: Int64, closedAt: Date?, at date: Date) {
        guard let index = flowIndex[id] else { return }
        let deltaIn = max(0, bytesIn - flows[index].bytesIn), deltaOut = max(0, bytesOut - flows[index].bytesOut)
        flows[index].bytesIn = bytesIn
        flows[index].bytesOut = bytesOut
        if let closedAt { flows[index].endedAt = closedAt }
        if deltaIn > 0 || deltaOut > 0 { stats.record(at: date, bytesIn: deltaIn, bytesOut: deltaOut) }
        let entry = log.update(id: id, bytesIn: bytesIn, bytesOut: bytesOut, duration: flows[index].duration(now: date))
        if closedAt != nil, let entry { persist(entry) }
    }

    /// Drops the oldest finished connections once the list grows too long.
    private func trimFlows() {
        var excess = flows.count - Self.maxFlows * 5 / 6
        flows.removeAll { flow in
            guard excess > 0, !flow.isOpen, flow.state != .pending else { return false }
            excess -= 1
            return true
        }
        flowIndex = Dictionary(uniqueKeysWithValues: flows.enumerated().map { ($1.id, $0) })
    }

    private func everySecond() {
        now = Date()
        seconds += 1
        stats.rollDay(now: now)
        if saved.isPaused, let end = saved.pausedUntil, now >= end { setPaused(false) }
        guard seconds % 20 == 0 else { return }
        if usageIsDirty {
            usageIsDirty = false
            scheduleSave()
        }
        if !RuleEngine.removeExpired(from: &saved.activeProfile.rules, now: now).isEmpty { configDidChange() }
        if log.trim(now: now) { rewriteLog() }
        if seconds % 60 == 0, mode == .live { try? store.save(stats, as: Self.statsFile) }
    }

    private func appDidQuit(bundleID: String) {
        let keys = Set(saved.activeProfile.rules.compactMap { rule -> String? in
            guard rule.lifetime == .untilQuit, let app = rule.app, app.signingID == bundleID else { return nil }
            return app.key
        })
        guard !keys.isEmpty else { return }
        for key in keys {
            RuleEngine.removeQuitRules(from: &saved.activeProfile.rules, appKey: key)
            backend.appDidQuit(key)
        }
        configDidChange()
    }

    // MARK: Derived state

    var protection: Protection {
        if saved.isBlockAll { return .blockAll }
        return saved.config.isPaused(at: now) ? .paused : .protected
    }

    var rules: [Rule] { saved.activeProfile.rules }
    var activeProfile: Profile { saved.activeProfile }
    var openFlowCount: Int { flows.reduce(0) { $0 + ($1.isOpen && $1.state == .allowed ? 1 : 0) } }

    func flow(_ id: UUID?) -> Flow? {
        guard let id, let index = flowIndex[id] else { return nil }
        return flows[index]
    }

    func rule(_ id: UUID?) -> Rule? {
        guard let id else { return nil }
        return rules.first { $0.id == id }
    }

    func blocklist(_ id: UUID?) -> Blocklist? {
        guard let id else { return nil }
        return blocklists.first { $0.id == id }
    }

    /// Every app seen in rules, connections and the log, for pickers.
    var knownApps: [AppIdentity] {
        var seen: [String: AppIdentity] = [:]
        for rule in rules { if let app = rule.app { seen[app.key] = app } }
        for flow in flows.suffix(600) { seen[flow.app.key] = flow.app }
        if isDemo { for app in DemoCatalog.apps { seen[app.identity.key] = app.identity } }
        return seen.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Protection switches

    func setBlockAll(_ on: Bool) {
        saved.isBlockAll = on
        configDidChange()
    }

    func setPaused(_ on: Bool) {
        saved.isPaused = on
        saved.pausedUntil = nil
        configDidChange()
    }

    /// Pauses for a set time; the filter resumes by itself even if the app is closed.
    func pause(for length: PauseLength) {
        saved.isPaused = true
        saved.pausedUntil = length == .untilResumed ? nil : Date().addingTimeInterval(TimeInterval(length.rawValue))
        configDidChange()
    }

    /// Seconds left of a timed pause, or `nil` when not paused or paused until resumed.
    var pauseRemaining: TimeInterval? {
        guard saved.isPaused, let end = saved.pausedUntil else { return nil }
        return max(0, end.timeIntervalSince(now))
    }

    func setSilent(_ on: Bool) {
        saved.isSilent = on
        configDidChange()
        if on {
            // Whatever was waiting gets the default.
            for flow in alerts { backend.resolve(flowID: flow.id, action: activeProfile.defaultAction) }
        }
    }

    func setDefaultAction(_ action: RuleAction) {
        saved.activeProfile.defaultAction = action
        configDidChange()
    }

    func setAlertTimeout(_ seconds: TimeInterval) {
        saved.alertTimeout = min(120, max(5, seconds))
        configDidChange()
    }

    // MARK: Profiles

    func selectProfile(_ id: UUID) {
        guard saved.profiles.contains(where: { $0.id == id }) else { return }
        saved.activeProfileID = id
        configDidChange()
    }

    @discardableResult
    func addProfile(named name: String) -> Profile {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = Profile(name: trimmed.isEmpty ? L.profileNew.t : trimmed)
        saved.profiles.append(profile)
        saved.activeProfileID = profile.id
        configDidChange()
        return profile
    }

    func renameProfile(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = saved.profiles.firstIndex(where: { $0.id == id && $0.builtin == nil }) else { return }
        saved.profiles[index].name = trimmed
        scheduleSave()
    }

    func deleteProfile(_ id: UUID) {
        guard let index = saved.profiles.firstIndex(where: { $0.id == id && $0.builtin == nil }) else { return }
        saved.profiles.remove(at: index)
        if saved.activeProfileID == id { saved.activeProfileID = saved.profiles.first?.id }
        configDidChange()
    }

    // MARK: Rules

    func save(_ rule: Rule) {
        if let index = saved.activeProfile.rules.firstIndex(where: { $0.id == rule.id }) {
            saved.activeProfile.rules[index] = rule
        } else {
            saved.activeProfile.rules.insert(rule, at: 0)
        }
        configDidChange()
    }

    func deleteRules(_ ids: Set<UUID>) {
        let removed = saved.activeProfile.rules.enumerated().filter { ids.contains($0.element.id) }
        guard !removed.isEmpty else { return }
        deletedRules = removed.map { ($0.offset, $0.element) }
        saved.activeProfile.rules.removeAll { ids.contains($0.id) }
        for id in ids { saved.ruleUsage?[id] = nil }
        configDidChange()
        notice = Notice(text: L.rulesDeleted.f(removed.count), canUndo: true)
    }

    /// Puts back the rules removed by the last delete, where they were.
    func undoDelete() {
        guard !deletedRules.isEmpty else { return }
        for item in deletedRules where !saved.activeProfile.rules.contains(where: { $0.id == item.rule.id }) {
            saved.activeProfile.rules.insert(item.rule, at: min(item.index, saved.activeProfile.rules.count))
        }
        deletedRules = []
        notice = nil
        configDidChange()
    }

    /// Rules that can never apply because another rule with the same conditions wins.
    var ruleConflicts: [UUID: RuleEngine.Conflict] {
        RuleEngine.conflicts(in: rules, now: now)
    }

    func usage(of ruleID: UUID) -> RuleUsage? {
        saved.ruleUsage?[ruleID]
    }

    /// What would happen to a connection right now, without touching the network.
    func test(_ request: FlowRequest) -> Decision {
        RuleEngine(config: saved.config, blocklists: blocklists).evaluate(request, now: Date())
    }

    // MARK: Apps

    func policy(for app: AppIdentity) -> AppPolicy {
        AppPolicy.of(appKey: app.key, in: rules, now: now)
    }

    /// Allows or blocks everything an app does, or goes back to asking when `action` is `nil`.
    /// Rules for single destinations are kept: they are more specific and still win.
    func setPolicy(_ action: RuleAction?, for app: AppIdentity) {
        saved.activeProfile.rules.removeAll { $0.app?.key == app.key && $0.coversWholeApp }
        if let action { saved.activeProfile.rules.insert(Rule(app: app, action: action), at: 0) }
        configDidChange()
    }

    /// Every app with rules or activity, with what it did. Apps seen most recently come first.
    var appActivity: [(app: AppIdentity, activity: AppActivity)] {
        var identities: [String: AppIdentity] = [:]
        for app in knownApps { identities[app.key] = app }
        var result: [(AppIdentity, AppActivity)] = []
        var seen = Set<String>()
        for item in AppActivity.summarize(log.entries) {
            let app = identities[item.key] ?? AppIdentity(signingID: item.key, name: item.name)
            result.append((app, item))
            seen.insert(item.key)
        }
        for app in identities.values.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        where !seen.contains(app.key) {
            result.append((app, AppActivity(key: app.key, name: app.name)))
        }
        return result
    }

    /// How many logged connections were allowed without any rule.
    var reviewCount: Int {
        log.entries.reduce(0) { $0 + ($1.needsReview ? 1 : 0) }
    }

    /// Starts a rule from a line of the log.
    func draftRule(from entry: LogEntry) {
        let app = knownApps.first { $0.key == entry.appKey } ?? AppIdentity(signingID: entry.appKey, name: entry.appName)
        var rule = Rule(app: app, action: entry.action == .block ? .allow : .block)
        rule.target = HostName.isValid(entry.host) ? .host(HostName.normalize(entry.host)) : .addresses(entry.address)
        rule.ports = PortRange(entry.port)
        rule.proto = entry.proto == .other ? nil : entry.proto
        rule.direction = entry.direction
        ruleDraft = RuleDraft(rule: rule, isNew: true)
        section = .rules
    }

    func setRule(_ id: UUID, enabled: Bool) {
        guard let index = saved.activeProfile.rules.firstIndex(where: { $0.id == id }) else { return }
        saved.activeProfile.rules[index].isEnabled = enabled
        configDidChange()
    }

    func duplicateRule(_ id: UUID) {
        guard let index = saved.activeProfile.rules.firstIndex(where: { $0.id == id }) else { return }
        var copy = saved.activeProfile.rules[index]
        copy.id = UUID()
        copy.createdAt = Date()
        saved.activeProfile.rules.insert(copy, at: index + 1)
        configDidChange()
    }

    func moveRules(from source: IndexSet, to destination: Int) {
        saved.activeProfile.rules.move(fromOffsets: source, toOffset: destination)
        configDidChange()
    }

    func newRuleDraft(app: AppIdentity? = nil) {
        ruleDraft = RuleDraft(rule: Rule(app: app, action: .block), isNew: true)
    }

    func editRule(_ rule: Rule) {
        ruleDraft = RuleDraft(rule: rule, isNew: false)
    }

    /// Starts a rule that matches the given connection exactly.
    func draftRule(from flow: Flow) {
        var rule = Rule(app: flow.app, action: flow.state == .blocked ? .allow : .block)
        rule.target = flow.host.map { .host(HostName.normalize($0)) } ?? .addresses(flow.address)
        rule.ports = PortRange(flow.port)
        rule.proto = flow.proto == .other ? nil : flow.proto
        rule.direction = flow.direction
        ruleDraft = RuleDraft(rule: rule, isNew: true)
        section = .rules
    }

    /// Reads the identity of an app bundle dropped from Finder.
    func identity(forAppAt url: URL) -> AppIdentity? {
        guard url.pathExtension == "app", let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
        var staticCode: SecStaticCode?
        var team: String?
        var isSigned = false
        if SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess, let staticCode {
            var information: CFDictionary?
            SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
            let info = information as? [String: Any]
            team = info?[kSecCodeInfoTeamIdentifier as String] as? String
            isSigned = info?[kSecCodeInfoIdentifier as String] != nil
        }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        let executable = bundle.executableURL?.path ?? url.path
        return AppIdentity(signingID: bundleID, teamID: team, name: name, path: executable, isSigned: isSigned)
    }

    // MARK: Alerts

    func answer(_ flow: Flow, action: RuleAction, duration: AlertDuration, scope: AlertScope) {
        if let lifetime = duration.lifetime(from: Date()) {
            var rule = Rule(app: flow.app, action: action)
            switch scope {
            case .anyDestination:
                break
            case .domain:
                rule.target = flow.host.map { .domain(HostName.parentDomain($0)) } ?? .addresses(flow.address)
            case .hostAndPort:
                rule.target = flow.host.map { .host(HostName.normalize($0)) } ?? .addresses(flow.address)
                rule.ports = PortRange(flow.port)
            }
            rule.lifetime = lifetime
            saved.activeProfile.rules.insert(rule, at: 0)
            configDidChange()
        }
        backend.resolve(flowID: flow.id, action: action)
    }

    /// Answers the oldest waiting alert once, from a menu command.
    func answerOldestAlert(_ action: RuleAction) {
        guard let flow = alerts.first else { return }
        answer(flow, action: action, duration: .once, scope: .hostAndPort)
    }

    func alertDeadline(_ flow: Flow) -> Date {
        flow.decideBy ?? flow.startedAt.addingTimeInterval(saved.config.decisionTimeout(for: flow.proto))
    }

    // MARK: Blocklists

    @discardableResult
    func importBlocklist(from url: URL) -> Bool {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            notice = Notice(text: L.blocklistUnreadable.t, isError: true)
            return false
        }
        let result = BlocklistParser.parse(text)
        guard !result.hosts.isEmpty else {
            notice = Notice(text: L.blocklistEmptyFile.t, isError: true)
            return false
        }
        blocklists.append(Blocklist(name: url.deletingPathExtension().lastPathComponent, hosts: result.hosts))
        blocklistsDidChange()
        notice = Notice(text: L.blocklistImported.f(result.hosts.count, result.invalidLines, result.duplicates))
        return true
    }

    func setBlocklist(_ id: UUID, enabled: Bool) {
        guard let index = blocklists.firstIndex(where: { $0.id == id }) else { return }
        blocklists[index].isEnabled = enabled
        blocklistsDidChange()
    }

    func renameBlocklist(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = blocklists.firstIndex(where: { $0.id == id }) else { return }
        blocklists[index].name = trimmed
        scheduleSave()
    }

    func deleteBlocklist(_ id: UUID) {
        blocklists.removeAll { $0.id == id }
        saved.blocklistHits[id] = nil
        blocklistsDidChange()
    }

    private func blocklistsDidChange() {
        backend.apply(blocklists: blocklists)
        scheduleSave()
    }

    // MARK: Data

    func exportRulesData() throws -> Data {
        try ExportBundle(profiles: saved.profiles).data()
    }

    func importRules(from data: Data) {
        do {
            let bundle = try ExportBundle.read(data)
            let added = ExportBundle.merge(bundle.profiles, into: &saved.profiles)
            configDidChange()
            notice = Notice(text: L.importDone.f(added.rules, added.profiles))
        } catch {
            notice = Notice(text: L.importFailed.t, isError: true)
        }
    }

    func clearLog() {
        log.removeAll()
        rewriteLog()
    }

    func applyLogLimits() {
        log.maxEntries = preferences.logMaxEntries
        log.maxAge = TimeInterval(preferences.logMaxDays) * 24 * 3600
        if log.trim(now: Date()) { rewriteLog() }
    }

    /// Removes rules, profiles, blocklists and history for the current mode.
    func resetEverything() {
        saved = SavedState()
        saved.activeProfileID = saved.profiles.first?.id
        if isDemo { saved.profiles[0].rules = DemoCatalog.seedRules() }
        blocklists = []
        log.removeAll()
        stats = TrafficStats()
        rewriteLog()
        backend.apply(blocklists: blocklists)
        configDidChange()
    }

    func setLanguage(_ language: Language) {
        preferences.language = language
        Localizer.shared.language = language
    }

    func setAppearance(_ mode: AppearanceMode) {
        preferences.appearance = mode
        AppearanceApplier.apply(mode, animated: true)
    }

    func finishSetup() {
        preferences.hasCompletedSetup = true
        isSetupVisible = false
    }
}

/// A rule being created or edited.
struct RuleDraft: Identifiable, Equatable {
    let id = UUID()
    var rule: Rule
    var isNew: Bool
}
