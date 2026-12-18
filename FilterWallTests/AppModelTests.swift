@testable import FilterWall
import XCTest

/// A backend the tests control by hand.
@MainActor
final class FakeBackend: FilterBackend {
    var onEvents: (([FlowEvent]) -> Void)?
    var onSync: ((SyncState) -> Void)?
    var statusAnswer: FilterStatus?
    private(set) var configs: [FilterConfig] = []
    private(set) var blocklists: [[Blocklist]] = []
    private(set) var resolved: [(id: UUID, action: RuleAction)] = []
    private(set) var quitApps: [String] = []
    private(set) var isRunning = false

    func start() { isRunning = true }
    func stop() { isRunning = false }
    func apply(config: FilterConfig) { configs.append(config) }
    func apply(blocklists: [Blocklist]) { self.blocklists.append(blocklists) }
    func resolve(flowID: UUID, action: RuleAction) { resolved.append((flowID, action)) }
    func appDidQuit(_ appKey: String) { quitApps.append(appKey) }

    func status() async -> FilterStatus? { statusAnswer }

    func send(_ events: FlowEvent...) { onEvents?(events) }
}

@MainActor
final class AppModelTests: XCTestCase {
    private var backend: FakeBackend!
    private var directory: URL!
    private var model: AppModel!

    private let chat = AppIdentity(signingID: "com.example.chat", teamID: "TEAM123456", name: "Chat")

    override func setUp() async throws {
        backend = FakeBackend()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("FilterWall-unit-\(UUID().uuidString)")
        model = makeModel()
        model.start()
    }

    override func tearDown() async throws {
        model.shutdown()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel() -> AppModel {
        let suite = "dev.ividi.FilterWall.unit.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let preferences = Preferences(defaults: defaults)
        preferences.language = .en
        let backend = backend!, directory = directory!
        return AppModel(preferences: preferences, makeStore: { _ in FileStore(directory: directory) }, makeBackend: { _ in backend })
    }

    private func flow(_ state: FlowState, host: String = "gateway.example.com", port: Int = 443, app: AppIdentity? = nil) -> Flow {
        Flow(id: UUID(), app: app ?? chat, host: host, address: "192.0.2.10", port: port, proto: .tcp, direction: .outbound,
             startedAt: Date(), state: state, reason: state == .pending ? .pending : .rule)
    }

    func testStartsInDemoWithSeedRulesAndPushesConfig() {
        XCTAssertTrue(model.isDemo)
        XCTAssertTrue(backend.isRunning)
        XCTAssertEqual(model.rules.count, DemoCatalog.seedRules().count)
        XCTAssertEqual(backend.configs.last?.rules.count, model.rules.count)
        XCTAssertEqual(model.saved.profiles.count, 3)
    }

    func testFlowEventsFeedListLogAndStatistics() {
        let allowed = flow(.allowed), blocked = flow(.blocked, host: "ads.example.com")
        backend.send(.opened(allowed, consumedRule: nil), .opened(blocked, consumedRule: nil))
        XCTAssertEqual(model.flows.count, 2)
        XCTAssertEqual(model.log.entries.count, 2)
        XCTAssertEqual(model.stats.allowedToday, 1)
        XCTAssertEqual(model.stats.blockedToday, 1)
        XCTAssertEqual(model.openFlowCount, 1)

        backend.send(.traffic(id: allowed.id, bytesIn: 500, bytesOut: 100))
        backend.send(.closed(id: allowed.id, bytesIn: 900, bytesOut: 150, at: Date()))
        XCTAssertEqual(model.flow(allowed.id)?.bytesIn, 900)
        XCTAssertNotNil(model.flow(allowed.id)?.endedAt)
        XCTAssertEqual(model.log.entries.first?.bytesOut, 150)
        XCTAssertEqual(model.openFlowCount, 0)
        let total = model.stats.samples(.hour, now: Date()).reduce(0) { $0 + $1.bytesIn }
        XCTAssertEqual(total, 900, "traffic is counted once, as a difference from the last report")
    }

    func testAlertAnsweredForeverCreatesScopedRule() {
        let pending = flow(.pending, host: "voice.chat.example.com", port: 3478)
        backend.send(.opened(pending, consumedRule: nil))
        XCTAssertEqual(model.alerts.map(\.id), [pending.id])
        XCTAssertTrue(model.log.entries.isEmpty, "a waiting connection is not logged yet")

        let before = model.rules.count
        model.answer(pending, action: .block, duration: .forever, scope: .domain)
        XCTAssertEqual(model.rules.count, before + 1)
        XCTAssertEqual(model.rules.first?.target, .domain("example.com"))
        XCTAssertEqual(model.rules.first?.action, .block)
        XCTAssertEqual(model.rules.first?.app, chat)
        XCTAssertEqual(backend.resolved.last?.id, pending.id)
        XCTAssertEqual(backend.configs.last?.rules.first?.id, model.rules.first?.id)

        backend.send(.decided(id: pending.id, state: .blocked, reason: .userDecision, ruleID: nil))
        XCTAssertTrue(model.alerts.isEmpty)
        XCTAssertEqual(model.flow(pending.id)?.state, .blocked)
        XCTAssertEqual(model.log.entries.count, 1)
    }

    func testAlertAnsweredOnceCreatesNoRule() {
        let pending = flow(.pending)
        backend.send(.opened(pending, consumedRule: nil))
        let before = model.rules.count
        model.answer(pending, action: .allow, duration: .once, scope: .anyDestination)
        XCTAssertEqual(model.rules.count, before)
        XCTAssertEqual(backend.resolved.last?.action, .allow)
    }

    func testAlertScopes() {
        let pending = flow(.pending, host: "api.chat.example.com", port: 8443)
        model.answer(pending, action: .allow, duration: .untilQuit, scope: .hostAndPort)
        XCTAssertEqual(model.rules.first?.target, .host("api.chat.example.com"))
        XCTAssertEqual(model.rules.first?.ports, PortRange(8443))
        XCTAssertEqual(model.rules.first?.lifetime, .untilQuit)
        model.answer(pending, action: .allow, duration: .forever, scope: .anyDestination)
        XCTAssertEqual(model.rules.first?.target, .any)
        XCTAssertNil(model.rules.first?.ports)
    }

    func testSilentModeAnswersWaitingAlertsWithDefault() {
        let pending = flow(.pending)
        backend.send(.opened(pending, consumedRule: nil))
        model.setDefaultAction(.block)
        model.setSilent(true)
        XCTAssertEqual(backend.configs.last?.isSilent, true)
        XCTAssertEqual(backend.resolved.last?.action, .block)
    }

    func testRuleEditingDuplicatingReorderingAndDeleting() {
        var rule = Rule(app: chat, action: .block, target: .host("a.example.com"))
        model.save(rule)
        XCTAssertEqual(model.rules.first?.id, rule.id)
        rule.action = .allow
        rule.notes = "changed"
        let count = model.rules.count
        model.save(rule)
        XCTAssertEqual(model.rules.count, count, "saving an existing rule replaces it")
        XCTAssertEqual(model.rule(rule.id)?.notes, "changed")

        model.duplicateRule(rule.id)
        XCTAssertEqual(model.rules.count, count + 1)
        XCTAssertEqual(model.rules[1].target, rule.target)
        XCTAssertNotEqual(model.rules[1].id, rule.id)

        model.setRule(rule.id, enabled: false)
        XCTAssertEqual(backend.configs.last?.rules.first?.isEnabled, false)

        model.moveRules(from: IndexSet(integer: 0), to: model.rules.count)
        XCTAssertEqual(model.rules.last?.id, rule.id)

        model.deleteRules([rule.id])
        XCTAssertNil(model.rule(rule.id))
    }

    func testDeletedRulesCanBeBroughtBack() {
        let before = model.rules.map(\.id)
        let victims = Set([before[1], before[3]])
        model.deleteRules(victims)
        XCTAssertEqual(model.rules.count, before.count - 2)
        XCTAssertEqual(model.notice?.canUndo, true)
        model.undoDelete()
        XCTAssertEqual(model.rules.map(\.id), before, "rules return to where they were")
        XCTAssertEqual(backend.configs.last?.rules.count, before.count)
        XCTAssertNil(model.notice)
        model.undoDelete()
        XCTAssertEqual(model.rules.count, before.count, "undoing twice adds nothing")
    }

    func testTimedAlertAnswersCreateExpiringRules() {
        let pending = flow(.pending, host: "cdn.example.com")
        model.answer(pending, action: .allow, duration: .minutes15, scope: .domain)
        guard case .until(let end)? = model.rules.first?.lifetime else { return XCTFail("expected an expiring rule") }
        XCTAssertEqual(end.timeIntervalSinceNow, 15 * 60, accuracy: 5)
        model.answer(pending, action: .block, duration: .hour, scope: .hostAndPort)
        guard case .until(let later)? = model.rules.first?.lifetime else { return XCTFail("expected an expiring rule") }
        XCTAssertEqual(later.timeIntervalSinceNow, 3600, accuracy: 5)
    }

    func testAlertDeadlineIsShorterForDatagrams() {
        var udp = flow(.pending, port: 3478)
        udp.proto = .udp
        let tcp = flow(.pending)
        XCTAssertEqual(model.alertDeadline(tcp).timeIntervalSince(tcp.startedAt), 30, accuracy: 0.01)
        XCTAssertEqual(model.alertDeadline(udp).timeIntervalSince(udp.startedAt), 8, accuracy: 0.01)
        udp.decideBy = udp.startedAt.addingTimeInterval(3)
        XCTAssertEqual(model.alertDeadline(udp).timeIntervalSince(udp.startedAt), 3, accuracy: 0.01, "the filter's own deadline wins")
    }

    func testMonitoringReachesTheFilterAndLeadsTheStatus() {
        XCTAssertFalse(model.isMonitoring)
        model.setMonitoring(true)
        XCTAssertEqual(model.protection, .monitoring)
        XCTAssertEqual(backend.configs.last?.isMonitoring, true)

        model.pause(for: .minutes5)
        XCTAssertEqual(model.protection, .paused, "a pause shows over monitoring")
        model.setPaused(false)
        model.setBlockAll(true)
        XCTAssertEqual(model.protection, .blockAll, "Block All shows over monitoring")
        model.setBlockAll(false)
        XCTAssertEqual(model.protection, .monitoring)

        model.setMonitoring(false)
        XCTAssertEqual(model.protection, .protected)
        XCTAssertEqual(backend.configs.last?.isMonitoring, false)
    }

    func testMonitoringCountsWhatWouldBeBlocked() {
        model.setMonitoring(true)
        var marked = flow(.allowed, host: "ads.example.org")
        marked.wouldBlock = true
        var unknown = flow(.allowed, host: "new.example.org")
        unknown.reason = .monitoring
        backend.send(.opened(marked, consumedRule: nil), .opened(unknown, consumedRule: nil), .opened(flow(.allowed), consumedRule: nil))

        XCTAssertEqual(model.wouldBlockCount, 1)
        XCTAssertEqual(model.reviewCount, 1)
        XCTAssertEqual(model.log.filtered(LogFilter(wouldBlock: true)).map(\.host), ["ads.example.org"])
        XCTAssertEqual(model.stats.blockedToday, 0, "nothing was really blocked")
    }

    func testMonitoringIsRememberedAndShownByTheTester() {
        model.save(Rule(app: chat, action: .block))
        model.setMonitoring(true)
        let decision = model.test(FlowRequest(app: chat, host: "gateway.example.com", address: "192.0.2.10", port: 443, proto: .tcp, direction: .outbound))
        XCTAssertEqual(decision.action, .allow)
        XCTAssertTrue(decision.wouldBlock)

        model.shutdown()
        model = makeModel()
        model.start()
        XCTAssertTrue(model.isMonitoring)
    }

    func testSyncStateFollowsTheBackend() {
        XCTAssertEqual(model.sync, .idle)
        XCTAssertFalse(model.isOutOfSync)
        backend.onSync?(.applying)
        XCTAssertEqual(model.sync, .applying)
        backend.onSync?(.failed)
        XCTAssertEqual(model.sync, .failed)
        XCTAssertFalse(model.isOutOfSync, "Demo mode has no real filter to fall out of step with")

        let before = backend.configs.count
        model.resendToFilter()
        XCTAssertEqual(backend.configs.count, before + 1)
        XCTAssertEqual(backend.configs.last, model.saved.config)
    }

    func testFilterStatusAndReportHoldNoTraffic() async throws {
        backend.statusAnswer = FilterStatus(startedAt: Date(), rules: 4, blocklistHosts: 120, waiting: 1, open: 3, handled: 77)
        backend.send(.opened(flow(.allowed, host: "secret-host.example.com"), consumedRule: nil))
        model.refreshFilterStatus()
        for _ in 0..<50 where model.filterStatus == nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(model.filterStatus?.handled, 77)
        XCTAssertFalse(model.isCheckingFilter)

        let report = model.diagnosticsReport(extensionStatus: "active")
        XCTAssertTrue(report.contains("Mode: demo"))
        XCTAssertTrue(report.contains("4 rules, 120 blocklist hosts, 77 handled, 3 open, 1 waiting"))
        XCTAssertFalse(report.contains("secret-host"))
        XCTAssertFalse(report.contains("192.0.2.10"))
        XCTAssertFalse(report.contains("Chat"))

        backend.statusAnswer = nil
        model.refreshFilterStatus()
        for _ in 0..<50 where model.filterStatus != nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(model.diagnosticsReport(extensionStatus: "active").contains("Filter: no answer"))
    }

    func testDemoBackendOnlyWatchesWhileMonitoring() async throws {
        let demo = DemoBackend(scripted: false)
        var flows: [Flow] = []
        var states: [SyncState] = []
        demo.onEvents = { events in
            for case .opened(let flow, _) in events { flows.append(flow) }
        }
        demo.onSync = { states.append($0) }
        demo.apply(config: FilterConfig(rules: DemoCatalog.seedRules(), isMonitoring: true))
        demo.start()
        try await Task.sleep(for: .seconds(4))
        demo.stop()

        if case .applied = states.last {} else { XCTFail("the simulator confirms the rules it was given") }
        XCTAssertFalse(flows.isEmpty)
        XCTAssertTrue(flows.allSatisfy { $0.state == .allowed }, "nothing is blocked and nothing waits")
        let status = await demo.status()
        XCTAssertEqual(status?.rules, DemoCatalog.seedRules().count)
        XCTAssertEqual(status?.handled, flows.count)
        XCTAssertEqual(status?.isMonitoring, true)
    }

    func testAlertWithNoWordFromTheFilterExpires() {
        var waiting = flow(.pending)
        waiting.startedAt = Date().addingTimeInterval(-60)
        waiting.decideBy = Date().addingTimeInterval(-30)
        let fresh = flow(.pending)
        backend.send(.opened(waiting, consumedRule: nil), .opened(fresh, consumedRule: nil))
        XCTAssertEqual(model.alerts.count, 2)

        let cleared = expectation(description: "the overdue alert leaves")
        Task {
            for _ in 0..<40 where model.alerts.count == 2 { try? await Task.sleep(for: .milliseconds(100)) }
            cleared.fulfill()
        }
        wait(for: [cleared], timeout: 6)
        XCTAssertEqual(model.alerts.map(\.id), [fresh.id], "only the one past its deadline is dropped")
        XCTAssertEqual(model.flow(waiting.id)?.reason, .alertTimeout)
        XCTAssertEqual(model.flow(waiting.id)?.state, .allowed, "it got the profile's default")
    }

    func testRuleUsedWhileTheAppWasAwayIsRemovedEverywhere() {
        var once = Rule(app: chat, action: .allow)
        once.lifetime = .once
        model.save(once)
        let work = model.saved.profiles[1].id
        model.selectProfile(work)
        model.save(once)
        let before = backend.configs.count

        backend.send(.ruleConsumed(once.id))
        XCTAssertFalse(model.saved.profiles.contains { $0.rules.contains { $0.id == once.id } })
        XCTAssertGreaterThan(backend.configs.count, before, "the filter is told, so it can forget the rule too")
        let again = backend.configs.count
        backend.send(.ruleConsumed(once.id))
        XCTAssertEqual(backend.configs.count, again, "a rule already gone changes nothing")
    }

    func testUndoDoesNotCrossProfilesAndRestoresUsage() {
        let rule = Rule(app: chat, action: .block)
        model.save(rule)
        var used = flow(.blocked)
        used.ruleID = rule.id
        backend.send(.opened(used, consumedRule: nil))
        XCTAssertEqual(model.usage(of: rule.id)?.count, 1)

        model.deleteRules([rule.id])
        model.undoDelete()
        XCTAssertNotNil(model.rule(rule.id))
        XCTAssertEqual(model.usage(of: rule.id)?.count, 1, "the rule comes back with its history")

        model.deleteRules([rule.id])
        XCTAssertEqual(model.notice?.canUndo, true)
        model.selectProfile(model.saved.profiles[1].id)
        XCTAssertNil(model.notice, "the offer to undo goes away with the profile")
        model.undoDelete()
        XCTAssertFalse(model.rules.contains { $0.id == rule.id }, "a rule deleted in one profile never lands in another")
    }

    func testQuitRulesFollowHelpersAndEveryProfile() {
        var helper = Rule(app: AppIdentity(signingID: "com.example.chat.helper", teamID: "TEAM123456", name: "Chat Helper"), action: .allow)
        helper.lifetime = .untilQuit
        var other = Rule(app: AppIdentity(signingID: "com.example.chatter", teamID: "TEAM123456", name: "Chatter"), action: .allow)
        other.lifetime = .untilQuit
        XCTAssertTrue(AppModel.quitRuleBelongs(helper, toBundleID: "com.example.chat"))
        XCTAssertFalse(AppModel.quitRuleBelongs(other, toBundleID: "com.example.chat"), "a longer name is not a helper")
        XCTAssertFalse(AppModel.quitRuleBelongs(Rule(app: chat, action: .allow), toBundleID: "com.example.chat"), "lasting rules stay")
    }

    func testQuitRulesOfAppsNoLongerOpenAreDroppedAtStart() {
        var temporary = Rule(app: chat, action: .allow)
        temporary.lifetime = .untilQuit
        var helper = Rule(app: AppIdentity(signingID: "com.example.browser.helper", teamID: "TEAM123456", name: "Helper"), action: .allow)
        helper.lifetime = .untilQuit
        let lasting = Rule(app: chat, action: .block, target: .host("ads.example.com"))
        model.save(temporary)
        model.save(helper)
        model.save(lasting)
        model.shutdown()

        model = makeModel()
        model.runningBundleIDs = { ["com.example.browser"] }
        model.start()
        XCTAssertNil(model.rule(temporary.id), "its app is not open any more")
        XCTAssertNotNil(model.rule(helper.id), "its app is still open")
        XCTAssertNotNil(model.rule(lasting.id))
    }

    func testUnreadableStateIsSetAsideNotOverwritten() throws {
        model.shutdown()
        let file = directory.appendingPathComponent("state.json")
        let damaged = Data("{ not json".utf8)
        try damaged.write(to: file)

        model = makeModel()
        model.start()
        XCTAssertEqual(model.notice?.isError, true)
        XCTAssertEqual(model.saved.profiles.count, 3, "the app still starts, on defaults")
        let kept = try Data(contentsOf: directory.appendingPathComponent("state.unreadable.json"))
        XCTAssertEqual(kept, damaged, "what could not be read is kept for the user")
    }

    func testProgramsSeenByTheRealFilterAreRememberedAcrossRestarts() {
        model.extensionManager.onStatusChange?(.active)
        XCTAssertFalse(model.isDemo)
        let tool = AppIdentity(signingID: "/opt/tools/bin/fetch", name: "fetch", path: "/opt/tools/bin/fetch", isSigned: false)
        backend.send(.opened(flow(.allowed, app: tool), consumedRule: nil))
        model.shutdown()

        let restarted = makeModel()
        restarted.start()
        restarted.extensionManager.onStatusChange?(.active)
        let remembered = restarted.knownApps.first { $0.key == tool.key }
        XCTAssertEqual(remembered?.path, "/opt/tools/bin/fetch")
        XCTAssertEqual(remembered?.isSigned, false)
        restarted.shutdown()
    }

    func testTheRealFilterStartsByOnlyWatching() {
        let live = AppModel.initialState(for: .live)
        XCTAssertEqual(live.isMonitoring, true)
        XCTAssertTrue(live.config.isMonitoring)
        XCTAssertTrue(live.profiles.allSatisfy(\.rules.isEmpty))
        let demo = AppModel.initialState(for: .demo)
        XCTAssertNotEqual(demo.isMonitoring, true)
        XCTAssertEqual(demo.profiles[0].rules.count, DemoCatalog.seedRules().count)
    }

    func testTimedPause() {
        model.pause(for: .minutes5)
        XCTAssertEqual(model.protection, .paused)
        XCTAssertEqual(model.pauseRemaining ?? 0, 300, accuracy: 3)
        XCTAssertEqual(backend.configs.last?.isPaused, true)
        XCTAssertNotNil(backend.configs.last?.pausedUntil)

        model.pause(for: .untilResumed)
        XCTAssertNil(model.pauseRemaining)
        XCTAssertNil(backend.configs.last?.pausedUntil)
        XCTAssertEqual(model.protection, .paused)

        model.setPaused(false)
        XCTAssertEqual(model.protection, .protected)
        XCTAssertNil(model.saved.pausedUntil)
    }

    func testRuleUsageIsCounted() {
        let rule = Rule(app: chat, action: .block, target: .host("ads.example.com"))
        model.save(rule)
        XCTAssertNil(model.usage(of: rule.id))
        var blocked = flow(.blocked, host: "ads.example.com")
        blocked.ruleID = rule.id
        backend.send(.opened(blocked, consumedRule: nil), .opened(blocked, consumedRule: nil))
        XCTAssertEqual(model.usage(of: rule.id)?.count, 2)
        XCTAssertNotNil(model.usage(of: rule.id)?.lastUsed)
        model.deleteRules([rule.id])
        XCTAssertNil(model.usage(of: rule.id), "usage goes with the rule")
    }

    func testRuleConflictsAreReported() {
        let allow = Rule(app: chat, action: .allow, target: .host("same.example.com"))
        let block = Rule(app: chat, action: .block, target: .host("same.example.com"))
        model.save(allow)
        model.save(block)
        XCTAssertEqual(model.ruleConflicts[allow.id], .overridden(by: block.id))
        XCTAssertNil(model.ruleConflicts[block.id])
    }

    func testRuleTester() {
        model.deleteRules(Set(model.rules.map(\.id)))
        let request = FlowRequest(app: chat, host: "api.example.com", address: "192.0.2.1", port: 443, proto: .tcp, direction: .outbound)
        XCTAssertNil(model.test(request).action, "with no rule the user would be asked")
        let rule = Rule(app: chat, action: .block, target: .domain("example.com"))
        model.save(rule)
        XCTAssertEqual(model.test(request).ruleID, rule.id)
        XCTAssertEqual(model.test(request).action, .block)
        XCTAssertEqual(model.rules.count, 1, "testing changes nothing")
        model.setSilent(true)
        var other = request
        other.host = "other.example.org"
        XCTAssertEqual(model.test(other).reason, .defaultAction)
    }

    func testAppPolicyAndActivity() {
        XCTAssertEqual(model.policy(for: chat), .ask)
        model.setPolicy(.block, for: chat)
        XCTAssertEqual(model.policy(for: chat), .always(.block))
        XCTAssertEqual(backend.configs.last?.rules.first?.app, chat)
        model.setPolicy(.allow, for: chat)
        XCTAssertEqual(model.policy(for: chat), .always(.allow))
        XCTAssertEqual(model.rules.filter { $0.app == chat }.count, 1, "the old blanket rule is replaced")

        model.save(Rule(app: chat, action: .block, target: .host("ads.example.com")))
        XCTAssertEqual(model.policy(for: chat), .custom(rules: 2))
        model.setPolicy(nil, for: chat)
        XCTAssertEqual(model.policy(for: chat), .custom(rules: 1), "rules for single destinations are kept")

        backend.send(.opened(flow(.allowed), consumedRule: nil), .opened(flow(.blocked, host: "ads.example.com"), consumedRule: nil))
        let item = model.appActivity.first { $0.app == chat }
        XCTAssertEqual(item?.activity.allowed, 1)
        XCTAssertEqual(item?.activity.blocked, 1)
        XCTAssertEqual(model.appActivity.first?.app, chat, "apps with activity come first")
        XCTAssertGreaterThan(model.appActivity.count, 1, "apps that only have rules are listed too")
    }

    func testConnectionsAllowedWithoutRuleNeedReview() {
        var unanswered = flow(.allowed, host: "new.example.com")
        unanswered.reason = .alertTimeout
        backend.send(.opened(unanswered, consumedRule: nil), .opened(flow(.allowed), consumedRule: nil))
        XCTAssertEqual(model.reviewCount, 1)
        let entry = try! XCTUnwrap(model.log.entries.first { $0.needsReview })
        model.draftRule(from: entry)
        XCTAssertEqual(model.ruleDraft?.rule.target, .host("new.example.com"))
        XCTAssertEqual(model.ruleDraft?.rule.action, .block)
        XCTAssertEqual(model.ruleDraft?.rule.app, chat)
        XCTAssertEqual(model.section, .rules)
    }

    func testInsightTextExistsForEveryKind() {
        for language in Language.allCases {
            model.setLanguage(language)
            for kind in ConnectionKind.allCases {
                XCTAssertFalse(InsightText.summary(kind).isEmpty)
                XCTAssertFalse(InsightText.cost(kind).isEmpty)
            }
        }
        model.setLanguage(.en)
        XCTAssertEqual(Format.clock(245), "4:05")
        XCTAssertEqual(Format.clock(3725), "1:02:05")
    }

    func testConsumedOneTimeRuleIsRemoved() {
        var once = Rule(app: chat, action: .allow)
        once.lifetime = .once
        model.save(once)
        backend.send(.opened(flow(.allowed), consumedRule: once.id))
        XCTAssertNil(model.rule(once.id))
    }

    func testDraftRuleFromConnection() {
        let blocked = flow(.blocked, host: "Tracker.Example.com", port: 8080)
        model.draftRule(from: blocked)
        let draft = model.ruleDraft?.rule
        XCTAssertEqual(draft?.action, .allow, "a blocked connection suggests the opposite")
        XCTAssertEqual(draft?.target, .host("tracker.example.com"))
        XCTAssertEqual(draft?.ports, PortRange(8080))
        XCTAssertEqual(draft?.direction, .outbound)
        XCTAssertEqual(model.section, .rules)
        XCTAssertEqual(model.ruleDraft?.isNew, true)
    }

    func testProtectionSwitches() {
        XCTAssertEqual(model.protection, .protected)
        model.setPaused(true)
        XCTAssertEqual(model.protection, .paused)
        model.setBlockAll(true)
        XCTAssertEqual(model.protection, .blockAll)
        XCTAssertEqual(backend.configs.last?.isBlockAll, true)
        model.setBlockAll(false)
        model.setPaused(false)
        XCTAssertEqual(model.protection, .protected)
        model.setAlertTimeout(1)
        XCTAssertEqual(model.saved.alertTimeout, 5, "the time limit has a floor")
    }

    func testProfiles() {
        let home = model.activeProfile
        let travel = model.addProfile(named: "  Travel ")
        XCTAssertEqual(model.activeProfile.id, travel.id)
        XCTAssertEqual(model.activeProfile.name, "Travel")
        XCTAssertTrue(model.rules.isEmpty)
        XCTAssertEqual(backend.configs.last?.rules.count, 0)

        model.renameProfile(travel.id, to: "Trips")
        XCTAssertEqual(model.activeProfile.name, "Trips")
        model.renameProfile(home.id, to: "Renamed")
        XCTAssertEqual(model.saved.profiles.first?.builtin, .home, "built-in profiles keep their identity")

        model.selectProfile(home.id)
        XCTAssertEqual(model.rules.count, DemoCatalog.seedRules().count)
        model.deleteProfile(home.id)
        XCTAssertEqual(model.saved.profiles.count, 4, "built-in profiles cannot be deleted")
        model.selectProfile(travel.id)
        model.deleteProfile(travel.id)
        XCTAssertEqual(model.saved.profiles.count, 3)
        XCTAssertEqual(model.activeProfile.id, home.id)
    }

    func testBlocklistImportToggleAndDelete() throws {
        let file = directory.appendingPathComponent("My List.txt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "0.0.0.0 ads.example.com\n# note\ntracker.example.net\nbroken line here\n".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertTrue(model.importBlocklist(from: file))
        XCTAssertEqual(model.blocklists.first?.name, "My List")
        XCTAssertEqual(model.blocklists.first?.hosts, ["ads.example.com", "tracker.example.net"])
        XCTAssertEqual(backend.blocklists.last?.count, 1)
        XCTAssertEqual(model.notice?.isError, false)

        let id = try XCTUnwrap(model.blocklists.first?.id)
        var blocked = flow(.blocked, host: "ads.example.com")
        blocked.blocklistID = id
        blocked.reason = .blocklist
        backend.send(.opened(blocked, consumedRule: nil))
        XCTAssertEqual(model.saved.blocklistHits[id], 1)

        model.setBlocklist(id, enabled: false)
        XCTAssertEqual(backend.blocklists.last?.first?.isEnabled, false)
        model.deleteBlocklist(id)
        XCTAssertTrue(model.blocklists.isEmpty)
        XCTAssertNil(model.saved.blocklistHits[id])

        let empty = directory.appendingPathComponent("empty.txt")
        try "# nothing\n".write(to: empty, atomically: true, encoding: .utf8)
        XCTAssertFalse(model.importBlocklist(from: empty))
        XCTAssertEqual(model.notice?.isError, true)
    }

    func testExportAndImportRules() throws {
        let data = try model.exportRulesData()
        model.deleteRules(Set(model.rules.map(\.id)))
        XCTAssertTrue(model.rules.isEmpty)
        model.importRules(from: data)
        XCTAssertEqual(model.rules.count, DemoCatalog.seedRules().count)
        model.importRules(from: Data("nope".utf8))
        XCTAssertEqual(model.notice?.isError, true)
    }

    func testStateIsSavedAndLoadedAgain() {
        let rule = Rule(app: chat, action: .block, target: .domain("example.org"))
        model.save(rule)
        model.setSilent(true)
        model.shutdown()

        let second = makeModel()
        second.start()
        XCTAssertEqual(second.rule(rule.id)?.target, .domain("example.org"))
        XCTAssertTrue(second.saved.isSilent)
        second.shutdown()
    }

    func testDemoLogIsNeverWrittenToDisk() {
        backend.send(.opened(flow(.blocked), consumedRule: nil))
        model.shutdown()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("log.ndjson").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("stats.json").path))
    }

    func testResetRestoresDemoDefaults() {
        model.deleteRules(Set(model.rules.map(\.id)))
        backend.send(.opened(flow(.allowed), consumedRule: nil))
        model.resetEverything()
        XCTAssertEqual(model.rules.count, DemoCatalog.seedRules().count)
        XCTAssertTrue(model.log.entries.isEmpty)
        XCTAssertEqual(model.stats.allowedToday, 0)
    }

    func testFlowListStaysBounded() {
        for _ in 0..<3200 {
            var closed = flow(.allowed)
            closed.endedAt = Date()
            backend.send(.opened(closed, consumedRule: nil))
        }
        XCTAssertLessThanOrEqual(model.flows.count, 3000)
        let last = model.flows.last!
        XCTAssertEqual(model.flow(last.id)?.id, last.id, "lookups still work after trimming")
    }

    func testLanguageSwitchIsImmediate() {
        model.setLanguage(.pt)
        XCTAssertEqual(L.navConnections.t, "Ligações")
        XCTAssertEqual(AppModel.Section.rules.title, "Regras")
        XCTAssertEqual(FlowState.blocked.label, "Bloqueada")
        model.setLanguage(.en)
        XCTAssertEqual(L.navConnections.t, "Connections")
        XCTAssertEqual(model.preferences.language, .en)
    }

    func testRuleSentences() {
        model.setLanguage(.en)
        let safari = AppIdentity(signingID: "com.example.safari", teamID: "T", name: "Safari")
        let block = Rule(app: safari, action: .block, target: .domain("example.com"), ports: PortRange(443))
        XCTAssertEqual(RuleText.sentence(block), "Blocks Safari from connecting to *.example.com on port 443")
        let allow = Rule(app: nil, action: .allow, target: .addresses("10.0.0.0/8"), ports: PortRange(8000, 8100), proto: .udp)
        XCTAssertEqual(RuleText.sentence(allow), "Allows any app to connect to 10.0.0.0/8 on ports 8000-8100 over UDP")
        XCTAssertEqual(RuleText.sentence(Rule(app: safari, action: .allow)), "Allows Safari to connect anywhere")
        model.setLanguage(.pt)
        XCTAssertEqual(RuleText.sentence(block), "Impede Safari de se ligar a *.example.com na porta 443")
        model.setLanguage(.en)
    }
}

@MainActor
final class ServiceTests: XCTestCase {
    func testPreferencesPersist() {
        let suite = "dev.ividi.FilterWall.unit.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = Preferences(defaults: defaults)
        XCTAssertEqual(first.appearance, .system)
        XCTAssertTrue(first.keepInMenuBar)
        XCTAssertFalse(first.hasCompletedSetup)
        first.appearance = .dark
        first.language = .pt
        first.logMaxDays = 30
        first.hasCompletedSetup = true
        let second = Preferences(defaults: defaults)
        XCTAssertEqual(second.appearance, .dark)
        XCTAssertEqual(second.language, .pt)
        XCTAssertEqual(second.logMaxDays, 30)
        XCTAssertTrue(second.hasCompletedSetup)
    }

    func testDemoBackendAppliesRulesAndAsksForTheRest() async throws {
        let backend = DemoBackend(scripted: true)
        var opened: [Flow] = []
        var decided: [UUID: FlowState] = [:]
        backend.onEvents = { events in
            for event in events {
                switch event {
                case .opened(let flow, _): opened.append(flow)
                case .decided(let id, let state, _, _): decided[id] = state
                default: break
                }
            }
        }
        backend.apply(config: FilterConfig(rules: DemoCatalog.seedRules()))
        backend.start()
        try await Task.sleep(for: .seconds(3))
        let waiting = try XCTUnwrap(opened.first { $0.state == .pending }, "the scripted demo raises an alert early")
        XCTAssertEqual(waiting.app.name, "Quill Chat")
        backend.resolve(flowID: waiting.id, action: .block)
        XCTAssertEqual(decided[waiting.id], .blocked)
        backend.stop()

        for flow in opened where flow.state != .pending {
            let expected = RuleEngine(config: FilterConfig(rules: DemoCatalog.seedRules())).evaluate(flow.request)
            XCTAssertEqual(flow.state, expected.state, "\(flow.app.name) → \(flow.displayHost)")
        }
    }

    func testDemoCatalogIsInventedAndStable() {
        for app in DemoCatalog.apps {
            XCTAssertTrue(DemoCatalog.isDemo(app.identity))
            XCTAssertNotNil(DemoCatalog.style(for: app.identity))
            for endpoint in app.endpoints {
                XCTAssertTrue(endpoint.host.hasSuffix(".example"), "\(endpoint.host) must be a reserved name")
                XCTAssertEqual(DemoCatalog.address(for: endpoint.host), DemoCatalog.address(for: endpoint.host))
                XCTAssertNotNil(IPAddress(DemoCatalog.address(for: endpoint.host)))
            }
        }
        XCTAssertNil(DemoCatalog.style(for: AppIdentity(signingID: "com.apple.Safari", name: "Safari")))
    }

    func testVerdictChartGrouping() {
        let samples = (0..<60).map { TrafficSample(date: Date(timeIntervalSince1970: Double($0)), allowed: 1, blocked: 2) }
        let grouped = VerdictChartCard.grouped(samples, into: 20)
        XCTAssertEqual(grouped.count, 20)
        XCTAssertEqual(grouped.reduce(0) { $0 + $1.allowed }, 60)
        XCTAssertEqual(grouped.first?.blocked, 6)
    }
}
