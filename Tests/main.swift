import Foundation

// Checks for the UI-free core. Run with scripts/test.sh.

nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var checks = 0

func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL (line \(line)): \(message)")
    }
}

func section(_ name: String, _ body: () -> Void) {
    print("• \(name)")
    body()
}

let browser = AppIdentity(signingID: "com.example.browser", teamID: "TEAM123456", name: "Browser")
let mail = AppIdentity(signingID: "com.example.mail", teamID: "TEAM123456", name: "Mail")
let script = AppIdentity(signingID: "tool", name: "tool", path: "/usr/local/bin/tool", isSigned: false)

func request(_ app: AppIdentity = browser, host: String? = "www.example.com", address: String = "93.184.216.34",
             port: Int = 443, proto: TransportProtocol = .tcp, direction: FlowDirection = .outbound) -> FlowRequest {
    FlowRequest(app: app, host: host, address: address, port: port, proto: proto, direction: direction)
}

func engine(_ rules: [Rule], silent: Bool = false, defaultAction: RuleAction = .allow, blockAll: Bool = false,
            paused: Bool = false, lists: [Blocklist] = []) -> RuleEngine {
    RuleEngine(config: FilterConfig(rules: rules, defaultAction: defaultAction, isSilent: silent, isBlockAll: blockAll, isPaused: paused),
               blocklists: lists)
}

section("App identity") {
    expect(browser.key == "TEAM123456.com.example.browser", "signed apps are keyed by team and identifier")
    expect(script.key == "path:/usr/local/bin/tool", "unsigned code is keyed by its path")
    var renamed = browser
    renamed.name = "Something Else"
    expect(renamed == browser, "a renamed copy keeps the same identity")
    let impostor = AppIdentity(signingID: "com.example.browser", teamID: "OTHERTEAM1", name: "Browser")
    expect(impostor != browser, "the same identifier from another team is a different app")
}

section("Rule matching") {
    expect(engine([Rule(app: browser, action: .block)]).evaluate(request()).action == .block, "app rule matches its app")
    expect(engine([Rule(app: browser, action: .block)]).evaluate(request(mail)).action == nil, "app rule ignores other apps")
    expect(engine([Rule(app: nil, action: .block)]).evaluate(request(mail)).action == .block, "a rule with no app matches every app")

    let host = Rule(app: browser, action: .block, target: .host("www.example.com"))
    expect(engine([host]).evaluate(request()).action == .block, "host matches exactly")
    expect(engine([host]).evaluate(request(host: "WWW.Example.com.")).action == .block, "host match ignores case and a trailing dot")
    expect(engine([host]).evaluate(request(host: "api.example.com")).action == nil, "host does not match a sibling")
    expect(engine([host]).evaluate(request(host: nil)).action == nil, "host rule needs a host name")

    let domain = Rule(app: browser, action: .block, target: .domain("example.com"))
    expect(engine([domain]).evaluate(request(host: "example.com")).action == .block, "domain matches itself")
    expect(engine([domain]).evaluate(request(host: "a.b.example.com")).action == .block, "domain matches subdomains")
    expect(engine([domain]).evaluate(request(host: "notexample.com")).action == nil, "domain does not match a lookalike")
    expect(RuleTarget.make(.domain, " *.Example.com ") == .domain("example.com"), "domain input is normalised")

    let single = Rule(app: nil, action: .block, target: .addresses("93.184.216.34"))
    expect(engine([single]).evaluate(request()).action == .block, "single address matches")
    let cidr = Rule(app: nil, action: .block, target: .addresses("10.0.0.0/8"))
    expect(engine([cidr]).evaluate(request(address: "10.20.30.40")).action == .block, "CIDR block matches inside")
    expect(engine([cidr]).evaluate(request(address: "11.0.0.1")).action == nil, "CIDR block does not match outside")
    let range = Rule(app: nil, action: .block, target: .addresses("192.168.1.10-192.168.1.20"))
    expect(engine([range]).evaluate(request(address: "192.168.1.15")).action == .block, "address range matches inside")
    expect(engine([range]).evaluate(request(address: "192.168.1.21")).action == nil, "address range excludes the next address")
    let v6 = Rule(app: nil, action: .block, target: .addresses("2001:db8::/32"))
    expect(engine([v6]).evaluate(request(address: "2001:db8:1::5")).action == .block, "IPv6 block matches")
    expect(engine([v6]).evaluate(request(address: "10.0.0.1")).action == nil, "IPv6 block ignores IPv4")
    expect(IPRange("not an address") == nil && IPRange("10.0.0.0/40") == nil, "invalid ranges are rejected")

    let port = Rule(app: browser, action: .block, ports: PortRange(443))
    expect(engine([port]).evaluate(request()).action == .block, "port matches")
    expect(engine([port]).evaluate(request(port: 80)).action == nil, "other port does not match")
    let ports = Rule(app: browser, action: .block, ports: PortRange("8000-8100"))
    expect(engine([ports]).evaluate(request(port: 8050)).action == .block, "port range matches inside")
    expect(engine([ports]).evaluate(request(port: 8101)).action == nil, "port range excludes outside")
    expect(PortRange("0") == nil && PortRange("70000") == nil && PortRange("a-b") == nil, "invalid ports are rejected")
    expect(PortRange("9000-8000")?.text == "8000-9000", "a reversed range is put in order")

    let udp = Rule(app: browser, action: .block, proto: .udp)
    expect(engine([udp]).evaluate(request(proto: .udp)).action == .block, "protocol matches")
    expect(engine([udp]).evaluate(request(proto: .tcp)).action == nil, "other protocol does not match")
    let inbound = Rule(app: browser, action: .block, direction: .inbound)
    expect(engine([inbound]).evaluate(request(direction: .inbound)).action == .block, "direction matches")
    expect(engine([inbound]).evaluate(request()).action == nil, "other direction does not match")

    var disabled = Rule(app: browser, action: .block)
    disabled.isEnabled = false
    expect(engine([disabled]).evaluate(request()).action == nil, "a disabled rule is skipped")
}

section("Priority") {
    let allowApp = Rule(app: browser, action: .allow)
    let blockHost = Rule(app: browser, action: .block, target: .host("www.example.com"))
    let decision = engine([allowApp, blockHost]).evaluate(request())
    expect(decision.action == .block && decision.ruleID == blockHost.id, "the more specific rule wins")
    expect(engine([blockHost, allowApp]).evaluate(request()).ruleID == blockHost.id, "order does not beat specificity")

    let globalBlock = Rule(app: nil, action: .block, target: .host("www.example.com"), ports: PortRange(443))
    expect(engine([globalBlock, allowApp]).evaluate(request()).action == .allow, "an app rule beats a rule for every app")

    let allowDomain = Rule(app: browser, action: .allow, target: .domain("example.com"))
    let blockDomain = Rule(app: browser, action: .block, target: .domain("example.com"))
    expect(engine([allowDomain, blockDomain]).evaluate(request()).action == .block, "block wins a tie")
    expect(engine([blockDomain, allowDomain]).evaluate(request()).action == .block, "block wins a tie in either order")

    let first = Rule(app: browser, action: .allow, target: .domain("example.com"))
    let second = Rule(app: browser, action: .allow, target: .domain("example.com"))
    expect(engine([first, second]).evaluate(request()).ruleID == first.id, "between equal rules the higher one is used")

    let hostRule = Rule(app: browser, action: .allow, target: .host("www.example.com"))
    let rangeRule = Rule(app: browser, action: .block, target: .addresses("93.184.216.0/24"))
    expect(engine([rangeRule, hostRule]).evaluate(request()).action == .allow, "an exact host beats an address range")
    expect(engine([rangeRule, allowDomain]).evaluate(request()).action == .block, "an address range beats a domain")

    let withPort = Rule(app: browser, action: .allow, target: .domain("example.com"), ports: PortRange(443))
    expect(engine([blockDomain, withPort]).evaluate(request()).action == .allow, "a port makes a rule more specific")
    expect(RuleEngine.specificity(of: withPort) > RuleEngine.specificity(of: blockDomain), "specificity is reported consistently")
}

section("Temporary rules") {
    let now = Date()
    var expiring = Rule(app: browser, action: .block)
    expiring.lifetime = .until(now.addingTimeInterval(60))
    expect(engine([expiring]).evaluate(request(), now: now).action == .block, "a timed rule applies before it expires")
    expect(engine([expiring]).evaluate(request(), now: now.addingTimeInterval(61)).action == nil, "a timed rule stops applying after")
    var rules = [expiring, Rule(app: mail, action: .allow)]
    let removed = RuleEngine.removeExpired(from: &rules, now: now.addingTimeInterval(120))
    expect(removed == [expiring.id] && rules.count == 1, "expired rules are removed")

    var once = Rule(app: browser, action: .allow)
    once.lifetime = .once
    var onceEngine = engine([once])
    let firstUse = onceEngine.decide(request())
    expect(firstUse.action == .allow && firstUse.consumedRuleID == once.id, "a one-time rule applies and reports that it was used")
    expect(onceEngine.decide(request()).action == nil, "a one-time rule applies only once")
    expect(engine([once]).evaluate(request()).consumedRuleID == once.id, "evaluate reports but does not consume")

    var untilQuit = Rule(app: browser, action: .allow)
    untilQuit.lifetime = .untilQuit
    var quitEngine = engine([untilQuit, Rule(app: mail, action: .allow)])
    expect(quitEngine.evaluate(request()).action == .allow, "an until-quit rule applies while the app runs")
    expect(quitEngine.appDidQuit(mail.key).isEmpty, "another app quitting leaves the rule alone")
    expect(quitEngine.appDidQuit(browser.key) == [untilQuit.id], "the rule goes when its app quits")
    expect(quitEngine.evaluate(request()).action == nil && quitEngine.config.rules.count == 1, "only that rule was removed")
}

section("Defaults, silent mode, pause and Block All") {
    expect(engine([]).evaluate(request()).action == nil, "with alerts on, an unknown connection is asked about")
    expect(engine([]).evaluate(request()).state == .pending, "an undecided connection is pending")
    let silentAllow = engine([], silent: true, defaultAction: .allow).evaluate(request())
    expect(silentAllow.action == .allow && silentAllow.reason == .defaultAction, "silent mode allows by default")
    expect(engine([], silent: true, defaultAction: .block).evaluate(request()).action == .block, "silent mode blocks by default when chosen")
    expect(engine([], defaultAction: .block).timeoutDecision() == Decision(action: .block, reason: .alertTimeout), "an unanswered alert gets the default")
    expect(engine([Rule(app: browser, action: .block)], silent: true).evaluate(request()).reason == .rule, "rules still apply in silent mode")

    let blocked = engine([Rule(app: browser, action: .allow)], blockAll: true).evaluate(request())
    expect(blocked.action == .block && blocked.reason == .blockAll, "Block All overrides allow rules")
    expect(engine([], blockAll: true).evaluate(request(host: nil, address: "127.0.0.1")).action == .allow, "Block All spares loopback")
    expect(engine([], blockAll: true).evaluate(request(host: nil, address: "::1")).action == .allow, "Block All spares IPv6 loopback")
    expect(engine([Rule(app: browser, action: .block)], paused: true).evaluate(request()).reason == .paused, "a paused filter allows everything")
    expect(engine([], blockAll: true, paused: true).evaluate(request()).action == .block, "Block All beats pause")

    let ownIDs: Set<String> = ["dev.ividi.FilterWall", "dev.ividi.FilterWall.Extension"]
    func essential(_ app: AppIdentity, port: Int = 443, proto: TransportProtocol = .tcp, address: String = "1.1.1.1") -> Bool {
        SystemBypass.isEssential(FlowRequest(app: app, host: nil, address: address, port: port, proto: proto, direction: .outbound),
                                 ownIdentifiers: ownIDs, ownTeamID: "TEAM123456")
    }
    expect(essential(AppIdentity(signingID: "com.apple.mDNSResponder", name: "mDNSResponder"), port: 53, proto: .udp), "name resolution is never filtered")
    expect(essential(AppIdentity(signingID: "com.apple.trustd", name: "trustd")), "the system's essential services are never filtered")
    expect(!essential(browser), "ordinary apps are filtered")
    expect(essential(AppIdentity(signingID: "dev.ividi.FilterWall.Extension", teamID: "TEAM123456", name: "x")), "the filter never blocks itself")
    expect(essential(script, address: "127.0.0.1"), "loopback is never filtered, whoever asks")

    // Anyone can sign a program ad hoc with any identifier; the filter reports those as unsigned.
    let fakeService = AppIdentity(signingID: "com.apple.trustd", name: "evil", path: "/tmp/evil", isSigned: false)
    expect(!essential(fakeService), "an unsigned program named like a system service is filtered")
    expect(!essential(fakeService, port: 53, proto: .udp), "and it gets no free pass for name resolution either")
    expect(fakeService.key == "path:/tmp/evil", "it is keyed by its path, so it inherits no rule made for the real one")
    expect(!essential(AppIdentity(signingID: "dev.ividi.FilterWall", teamID: "OTHERTEAM1", name: "x")), "another team using FilterWall's identifier is filtered")
    expect(!essential(AppIdentity(signingID: "dev.ividi.FilterWallHelper", teamID: "TEAM123456", name: "x")), "only FilterWall's exact identifiers are spared")
    expect(!essential(AppIdentity(signingID: "com.apple.trustd", teamID: "OTHERTEAM1", name: "x")), "a team-signed app named like a system service is filtered")
    expect(!SystemBypass.isEssential(request(AppIdentity(signingID: "dev.ividi.FilterWall", name: "x")), ownIdentifiers: ownIDs, ownTeamID: nil),
           "without a team of its own, the filter spares nothing by identifier")
    let realSafari = AppIdentity(signingID: "com.apple.Safari", name: "Safari")
    let fakeSafari = AppIdentity(signingID: "com.apple.Safari", name: "Safari", path: "/tmp/Safari", isSigned: false)
    let safariRule = engine([Rule(app: realSafari, action: .allow)], silent: true, defaultAction: .block)
    expect(safariRule.evaluate(request(realSafari)).action == .allow && safariRule.evaluate(request(fakeSafari)).action == .block,
           "a rule for an Apple app does not cover an impostor with the same identifier")
}

section("One-time rules and long connections") {
    var once = Rule(app: browser, action: .allow)
    once.lifetime = .once
    var waiting = RuleEngine(config: FilterConfig(rules: [once]))
    let first = waiting.decide(request()), second = waiting.decide(request(host: "other.example.com"))
    expect(first.action == .allow && first.consumedRuleID == once.id, "the first waiting connection uses the one-time rule")
    expect(second.action == nil, "the next one finds it gone and has to ask")

    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func flow(_ index: Int) -> Flow {
        Flow(id: UUID(), app: browser, host: "h\(index).example.com", address: "93.184.216.34", port: 443, proto: .tcp,
             direction: .outbound, startedAt: start.addingTimeInterval(Double(index)), state: .allowed, reason: .rule)
    }
    var log = LogStore(maxEntries: 100_000)
    let long = flow(0)
    log.append(LogEntry(flow: long, now: start))
    for index in 1...4500 { log.append(LogEntry(flow: flow(index), now: start)) }
    let closed = log.update(id: long.id, bytesIn: 9000, bytesOut: 10, duration: 7200)
    expect(closed?.bytesIn == 9000 && log.entries[0].duration == 7200, "a connection that outlived thousands of others is still updated when it closes")

    var open = LogEntry(flow: long, now: start), done = open
    done.bytesIn = 5000
    done.duration = 60
    open.bytesIn = 10
    let other = LogEntry(flow: flow(1), now: start)
    let cleaned = LogStore.deduplicated([open, other, done])
    expect(cleaned.count == 2 && cleaned.map(\.id) == [other.id, long.id], "a connection saved twice is kept once")
    expect(cleaned.last?.bytesIn == 5000, "and the later line, with the final totals, is the one kept")
    expect(LogStore.deduplicated([open, other]) == [open, other], "a log without repeats is left alone")
}

section("Profiles") {
    var state = SavedState()
    expect(state.profiles.map(\.builtin) == [.home, .work, .publicWiFi], "three profiles come built in")
    state.activeProfileID = state.profiles[0].id
    state.activeProfile.rules = [Rule(app: browser, action: .block)]
    expect(RuleEngine(config: state.config).evaluate(request()).action == .block, "the active profile's rules apply")
    state.activeProfileID = state.profiles[2].id
    state.isSilent = true
    let config = state.config
    expect(config.rules.isEmpty && config.defaultAction == .block, "switching profile switches rules and default")
    expect(RuleEngine(config: config).evaluate(request()).action == .block, "Public Wi-Fi blocks by default")
    state.activeProfileID = state.profiles[0].id
    expect(state.config.rules.count == 1, "the first profile kept its rules")
    let custom = Profile(name: "Travel", defaultAction: .block)
    state.activeProfile = custom
    expect(state.profiles.count == 4 && state.profiles.last?.name == "Travel", "a new profile is added")
}

section("Blocklists") {
    let text = """
    # comment line
    0.0.0.0 ads.example.com
    127.0.0.1   tracker.example.net  # trailing comment
    127.0.0.1 localhost
    plain.example.org
    ADS.example.com
    ||filter.example.io^
    not a host line
    bad_host
    10.0.0.1 router.example.com

    ! another comment
    0.0.0.0 one.example.com two.example.com
    """
    let result = BlocklistParser.parse(text)
    expect(result.hosts == ["ads.example.com", "filter.example.io", "one.example.com", "plain.example.org",
                            "tracker.example.net", "two.example.com"], "hosts and plain formats are read, sorted: \(result.hosts)")
    expect(result.duplicates == 1, "duplicates are counted once: \(result.duplicates)")
    expect(result.invalidLines == 3, "invalid lines are counted: \(result.invalidLines)")
    expect(BlocklistParser.parse("").hosts.isEmpty, "an empty file gives no hosts")

    let list = Blocklist(name: "Test", hosts: result.hosts)
    let decision = engine([], lists: [list]).evaluate(request(mail, host: "ads.example.com"))
    expect(decision.action == .block && decision.reason == .blocklist && decision.blocklistID == list.id, "a listed host is blocked for any app")
    expect(engine([], lists: [list]).evaluate(request(host: "cdn.ads.example.com")).action == .block, "subdomains of a listed host are blocked")
    expect(engine([], lists: [list]).evaluate(request(host: "example.com")).action == nil, "the parent of a listed host is not blocked")
    var off = list
    off.isEnabled = false
    expect(engine([], lists: [off]).evaluate(request(host: "ads.example.com")).action == nil, "a disabled list does nothing")
    expect(engine([Rule(app: browser, action: .allow)], lists: [list]).evaluate(request(host: "ads.example.com")).action == .allow,
           "an app's own rule beats a blocklist")
    expect(engine([Rule(app: nil, action: .allow, target: .host("ads.example.com"))], lists: [list])
        .evaluate(request(host: "ads.example.com")).action == .block, "a blocklist wins a tie with a global allow")
}

section("Log") {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func flow(_ app: AppIdentity, _ host: String, _ state: FlowState, at offset: TimeInterval) -> Flow {
        Flow(id: UUID(), app: app, host: host, address: "192.0.2.1", port: 443, proto: .tcp, direction: .outbound,
             startedAt: start.addingTimeInterval(offset), state: state, reason: .rule)
    }
    var log = LogStore(maxEntries: 5, maxAge: 3600)
    let flows = [flow(browser, "a.example.com", .allowed, at: 0), flow(mail, "mail.example.com", .blocked, at: 10),
                 flow(browser, "b.example.com", .blocked, at: 20), flow(mail, "imap.example.net", .allowed, at: 30)]
    for item in flows { log.append(LogEntry(flow: item, now: item.startedAt)) }

    expect(log.filtered(LogFilter()).map(\.host) == ["imap.example.net", "b.example.com", "mail.example.com", "a.example.com"], "newest first")
    expect(log.filtered(LogFilter(action: .block)).count == 2, "filter by verdict")
    expect(log.filtered(LogFilter(appKey: mail.key)).count == 2, "filter by app")
    expect(log.filtered(LogFilter(host: "example.com")).count == 3, "filter by host covers subdomains")
    expect(log.filtered(LogFilter(text: "IMAP")).count == 1, "text search ignores case")
    expect(log.filtered(LogFilter(text: "443")).count == 4, "text search finds a port")
    expect(log.filtered(LogFilter(from: start.addingTimeInterval(15))).count == 2, "filter from a time")
    expect(log.filtered(LogFilter(from: start.addingTimeInterval(5), to: start.addingTimeInterval(25))).count == 2, "filter by interval")
    expect(log.filtered(LogFilter(text: "b.example", action: .allow)).isEmpty, "filters combine")

    let updated = log.update(id: flows[0].id, bytesIn: 1000, bytesOut: 200, duration: 3)
    expect(updated?.bytesIn == 1000 && log.entries[0].duration == 3, "totals are updated when a connection closes")
    expect(log.update(id: UUID(), bytesIn: 1, bytesOut: 1, duration: 1) == nil, "an unknown id is ignored")

    for index in 0..<4 { log.append(LogEntry(flow: flow(browser, "x\(index).example.com", .allowed, at: 40 + Double(index)), now: start)) }
    expect(log.trim(now: start.addingTimeInterval(60)) && log.entries.count == 5, "the size limit drops the oldest")
    expect(log.entries.first?.host == "imap.example.net", "the newest entries are kept")
    expect(log.trim(now: start.addingTimeInterval(3600 + 41)) && log.entries.count == 3, "the age limit drops old entries")
    expect(!log.trim(now: start.addingTimeInterval(3600 + 41)), "trimming again changes nothing")

    let csv = LogStore.csv(log.entries)
    expect(csv.hasPrefix(LogStore.csvHeader + "\n") && csv.split(separator: "\n").count == 4, "CSV has a header and one line per entry")
    expect(LogStore.csvField("a,b") == "\"a,b\"" && LogStore.csvField("say \"hi\"") == "\"say \"\"hi\"\"\"", "CSV fields are quoted")
    expect(LogStore.csvField("=SUM(A1)") == "'=SUM(A1)", "CSV fields cannot start a formula")

    let lines = LogStore.encodeLines(log.entries)
    expect(LogStore.decodeLines(lines) == log.entries, "entries survive a round trip through lines")
    var damaged = lines
    damaged.append(Data("{broken\n".utf8))
    expect(LogStore.decodeLines(damaged).count == log.entries.count, "a damaged line is skipped")
}

section("Statistics") {
    let now = Date(timeIntervalSince1970: 1_800_000_000.5)
    var series = TrafficSeries(bucket: 1, capacity: 60)
    series.record(at: now, bytesIn: 100, bytesOut: 10, allowed: 1)
    series.record(at: now, bytesIn: 50, blocked: 1)
    series.record(at: now.addingTimeInterval(-5), bytesIn: 7)
    series.record(at: now.addingTimeInterval(-100), bytesIn: 999)
    let samples = series.samples(now: now)
    expect(samples.count == 60, "a series always returns its capacity")
    expect(samples.last?.bytesIn == 150 && samples.last?.bytesOut == 10 && samples.last?.allowed == 1 && samples.last?.blocked == 1,
           "values in the same bucket add up")
    expect(samples[54].bytesIn == 7 && samples[53].bytesIn == 0, "gaps are filled with zeros")
    expect(samples.reduce(0) { $0 + $1.bytesIn } == 157, "samples older than the window are left out")
    expect(zip(samples, samples.dropFirst()).allSatisfy { $0.date < $1.date }, "samples are in time order")

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    var stats = TrafficStats()
    stats.record(at: now, allowed: 2, blocked: 1, calendar: calendar)
    stats.record(at: now.addingTimeInterval(-2), bytesIn: 3000, bytesOut: 600, calendar: calendar)
    stats.record(at: now.addingTimeInterval(-1), bytesIn: 3000, bytesOut: 600, calendar: calendar)
    expect(stats.allowedToday == 2 && stats.blockedToday == 1, "today's counters add up")
    let rate = stats.currentRate(now: now, window: 3)
    expect(rate.bytesIn == 2000 && rate.bytesOut == 400, "rate is averaged over the last full seconds: \(rate)")
    expect(stats.samples(.hour, now: now).suffix(2).reduce(0) { $0 + $1.bytesIn } == 6000, "the hour view groups by minute")
    expect(stats.samples(.day, now: now).count == 96, "the day view has 96 quarter hours")
    stats.record(at: now.addingTimeInterval(86400), allowed: 1, calendar: calendar)
    expect(stats.allowedToday == 1 && stats.blockedToday == 0, "counters restart on a new day")

    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func entry(_ app: AppIdentity, _ host: String, bytes: Int64, blocked: Bool = false, at offset: TimeInterval = 0) -> LogEntry {
        var flow = Flow(id: UUID(), app: app, host: host, address: "192.0.2.1", port: 443, proto: .tcp, direction: .outbound,
                        startedAt: start.addingTimeInterval(offset), state: blocked ? .blocked : .allowed, reason: .rule)
        flow.bytesIn = bytes
        return LogEntry(flow: flow, now: start)
    }
    let entries = [entry(browser, "a.example.com", bytes: 10), entry(browser, "a.example.com", bytes: 20),
                   entry(browser, "b.example.com", bytes: 5, blocked: true), entry(mail, "a.example.com", bytes: 900),
                   entry(mail, "old.example.com", bytes: 1, at: -500)]
    let apps = UsageRanking.topApps(entries, since: start, limit: 5)
    expect(apps.map(\.name) == ["Browser", "Mail"], "apps are ranked by connections")
    expect(apps[0].connections == 3 && apps[0].bytes == 35 && apps[0].blocked == 1, "totals per app are right")
    let hosts = UsageRanking.topHosts(entries, since: start, limit: 1)
    expect(hosts.count == 1 && hosts[0].name == "a.example.com" && hosts[0].connections == 3, "hosts are ranked and limited")
    expect(ByteFormat.string(0) == "0 B" && ByteFormat.string(999) == "999 B", "bytes are shown whole")
    expect(ByteFormat.string(1500) == "1.5 KB" && ByteFormat.string(250_000_000) == "250 MB", "larger sizes get a unit")
    expect(ByteFormat.string(1500, decimalSeparator: ",") == "1,5 KB", "the decimal separator follows the language")
}

section("Import, export and saving") {
    var home = Profile(name: "Home", builtin: .home)
    var timed = Rule(app: browser, action: .block, target: .domain("example.com"), ports: PortRange(8000, 8100), proto: .tcp,
                     direction: .outbound, notes: "note")
    timed.lifetime = .until(Date(timeIntervalSince1970: 1_900_000_000))
    home.rules = [timed, Rule(app: nil, action: .allow, target: .addresses("10.0.0.0/8"))]
    let travel = Profile(name: "Travel", rules: [Rule(app: mail, action: .allow)], defaultAction: .block)

    let data = try! ExportBundle(profiles: [home, travel]).data()
    let read = try! ExportBundle.read(data)
    expect(read.profiles == [home, travel], "profiles and rules survive export and import")
    expect(read.profiles[0].rules[0].lifetime == timed.lifetime, "rule details survive too")

    expect((try? ExportBundle.read(Data("nonsense".utf8))) == nil, "a file that is not an export is refused")
    let future = try! ExportBundle(version: 99, profiles: [home]).data()
    do {
        _ = try ExportBundle.read(future)
        expect(false, "a newer format must be refused")
    } catch {
        expect(error as? ExportBundle.ImportError == .unsupportedVersion(99), "a newer format is refused with a reason")
    }
    expect((try? ExportBundle.read(try! ExportBundle(profiles: []).data())) == nil, "an empty export is refused")

    var existing = Profile.defaults()
    existing[0].rules = [timed]
    let added = ExportBundle.merge([home, travel], into: &existing)
    expect(added.profiles == 1 && added.rules == 2, "merge adds what is new: \(added)")
    expect(existing.count == 4 && existing[0].rules.count == 2, "merge does not duplicate known rules")
    let again = ExportBundle.merge([home, travel], into: &existing)
    expect(again.profiles == 0 && again.rules == 0, "importing twice changes nothing")

    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FilterWall-core-tests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = FileStore(directory: directory)
    expect(store.load(SavedState.self, from: "state.json") == nil, "nothing to load at first")
    var state = SavedState(profiles: [home, travel], activeProfileID: travel.id, isSilent: true, isBlockAll: true, alertTimeout: 45)
    state.blocklistHits[UUID()] = 12
    try! store.save(state, as: "state.json")
    expect(store.load(SavedState.self, from: "state.json") == state, "state is read back as it was saved")
    expect(store.exists("state.json") && !store.exists("other.json"), "files are where they should be")
    try! store.write(Data("{ damaged".utf8), as: "state.json")
    expect(store.load(SavedState.self, from: "state.json") == nil, "a damaged file loads as nothing instead of crashing")

    let flowA = Flow(id: UUID(), app: browser, host: "a.example.com", address: "192.0.2.1", port: 443, proto: .tcp,
                     direction: .outbound, startedAt: Date(timeIntervalSince1970: 1_800_000_000), state: .allowed, reason: .rule)
    let entryA = LogEntry(flow: flowA, now: flowA.startedAt)
    try! store.append(LogStore.encodeLines([entryA]), to: "log.ndjson")
    try! store.append(LogStore.encodeLines([entryA]), to: "log.ndjson")
    expect(store.read("log.ndjson").map(LogStore.decodeLines)?.count == 2, "log lines are appended")
    store.remove("log.ndjson")
    expect(!store.exists("log.ndjson"), "files can be removed")

    let blocklists = [Blocklist(name: "List", hosts: ["a.example.com"])]
    try! store.save(blocklists, as: "blocklists.json")
    expect(store.load([Blocklist].self, from: "blocklists.json") == blocklists, "blocklists are saved and read")

    let config = state.config
    expect(IPCCoding.decode(FilterConfig.self, from: IPCCoding.encode(config)) == config, "the config survives the trip to the filter")
    let event = FlowEvent.opened(flowA, consumedRule: timed.id)
    if case .opened(let decoded, let consumed)? = IPCCoding.decode([FlowEvent].self, from: IPCCoding.encode([event]))?.first {
        expect(decoded == flowA && consumed == timed.id, "flow events survive the trip to the app")
    } else {
        expect(false, "flow events must decode")
    }
}

section("Host names") {
    expect(HostName.isValid("api.example.com") && HostName.isValid("a-b.example.co.uk"), "ordinary names are valid")
    expect(!HostName.isValid("localhost") && !HostName.isValid("-bad.example.com") && !HostName.isValid("a..b.com"), "odd names are not")
    expect(!HostName.isValid("192.168.1.1"), "an address is not a host name")
    expect(HostName.parentDomain("a.b.example.com") == "example.com" && HostName.parentDomain("example.com") == "example.com", "parent domain")
}

section("Timed pause and waiting limits") {
    let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    var config = FilterConfig(rules: [Rule(app: browser, action: .block)], isPaused: true)
    config.pausedUntil = start.addingTimeInterval(300)
    let timed = RuleEngine(config: config)
    expect(timed.evaluate(request(), now: start).reason == .paused, "a timed pause allows everything while it lasts")
    expect(timed.evaluate(request(), now: start.addingTimeInterval(299)).action == .allow, "still paused just before the end")
    expect(timed.evaluate(request(), now: start.addingTimeInterval(300)).action == .block, "rules apply again when the pause runs out")
    config.pausedUntil = nil
    expect(RuleEngine(config: config).evaluate(request(), now: start.addingTimeInterval(1e7)).reason == .paused, "an open pause lasts until resumed")
    config.isPaused = false
    config.pausedUntil = start.addingTimeInterval(300)
    expect(!config.isPaused(at: start), "an end date alone does not pause")

    var limits = FilterConfig(alertTimeout: 30)
    expect(limits.decisionTimeout(for: .tcp) == 30, "TCP waits as long as the user chose")
    expect(limits.decisionTimeout(for: .udp) == 8 && limits.decisionTimeout(for: .other) == 8, "datagrams wait less than the system's 10 seconds")
    limits.alertTimeout = 5
    expect(limits.decisionTimeout(for: .udp) == 5, "a shorter setting is kept")
    expect(FilterConfig.datagramDecisionLimit < 10, "the datagram limit stays under the system's")

    let old = Data(#"{"rules":[],"defaultAction":"allow","isSilent":false,"isBlockAll":false,"isPaused":true,"alertTimeout":30}"#.utf8)
    expect(IPCCoding.decode(FilterConfig.self, from: old)?.isPaused(at: start) == true, "a config saved before timed pauses still loads")
    let state = Data(#"{"profiles":[],"isSilent":true,"isBlockAll":false,"isPaused":false,"alertTimeout":30,"blocklistHits":[]}"#.utf8)
    expect(FileStore.decoder().decodeOrNil(SavedState.self, from: state)?.isSilent == true, "a state saved before rule usage still loads")
}

section("Rule conflicts") {
    let allow = Rule(app: browser, action: .allow, target: .domain("example.com"))
    let block = Rule(app: browser, action: .block, target: .domain("Example.com."))
    let twin = Rule(app: browser, action: .allow, target: .domain("example.com"))
    let other = Rule(app: mail, action: .allow, target: .domain("example.com"))
    let narrower = Rule(app: browser, action: .allow, target: .domain("example.com"), ports: PortRange(443))
    expect(RuleEngine.conflicts(in: [allow, other, narrower]).isEmpty, "different conditions never conflict")
    let found = RuleEngine.conflicts(in: [allow, block, twin, other, narrower])
    expect(found[allow.id] == .overridden(by: block.id) && found[twin.id] == .overridden(by: block.id), "a block rule with the same conditions wins")
    expect(found[block.id] == nil && found.count == 2, "the winner itself is not flagged")
    expect(RuleEngine.conflicts(in: [allow, twin])[twin.id] == .duplicate(of: allow.id), "the second identical rule is a duplicate")
    var disabled = block
    disabled.isEnabled = false
    expect(RuleEngine.conflicts(in: [allow, disabled]).isEmpty, "disabled rules are left out")
    var once = block
    once.lifetime = .once
    expect(RuleEngine.conflicts(in: [allow, once]).isEmpty, "one-time rules are left out")
    // The flags agree with what the engine really does.
    expect(engine([allow, block, twin]).evaluate(request()).ruleID == block.id, "the engine picks the same winner")
}

section("Connection insight") {
    func kind(_ host: String?, _ port: Int, _ proto: TransportProtocol = .tcp, address: String = "93.184.216.34",
              _ direction: FlowDirection = .outbound) -> ConnectionKind {
        ConnectionKind.classify(host: host, address: address, port: port, proto: proto, direction: direction)
    }
    expect(kind("www.example.com", 443) == .secureWeb && kind("www.example.com", 80) == .web, "web ports")
    expect(kind("imap.example.com", 993) == .mail && kind("smtp.example.com", 587) == .mail, "mail ports")
    expect(kind(nil, 53, .udp) == .nameLookup && kind(nil, 123, .udp) == .timeSync, "name lookups and time")
    expect(kind("telemetry.example.com", 443) == .tracking && kind("ads-api.example.com", 443) == .tracking, "names that suggest tracking")
    expect(kind("roads.example.com", 443) == .secureWeb && kind("download.example.com", 443) == .secureWeb, "whole labels only, not parts of words")
    expect(kind("updates.example.com", 443) == .softwareUpdate, "names that suggest updates")
    expect(kind("stun.example.com", 3478, .udp) == .calls && kind("host.example.com", 22) == .remoteLogin, "calls and remote login")
    expect(kind("nas.local", 445, address: "192.168.1.20") == .fileSharing && kind(nil, 5353, .udp) == .localDiscovery, "local services")
    expect(kind(nil, 9000, address: "192.168.1.20") == .localNetwork && kind(nil, 9000, address: "8.8.8.8") == .unknown, "local addresses")
    expect(kind("peer.example.com", 51000, .tcp, .inbound) == .incoming, "incoming connections")
    expect(IPAddress("10.1.2.3")!.isPrivate && IPAddress("172.20.0.1")!.isPrivate && IPAddress("fe80::1")!.isPrivate
        && IPAddress("fd12::1")!.isPrivate, "private ranges")
    expect(!IPAddress("172.32.0.1")!.isPrivate && !IPAddress("8.8.8.8")!.isPrivate && !IPAddress("2001:db8::1")!.isPrivate, "public ranges")
}

section("Apps and review") {
    func entry(_ app: AppIdentity, host: String, state: FlowState, reason: VerdictReason, bytes: Int64 = 0, at offset: TimeInterval) -> LogEntry {
        var flow = Flow(id: UUID(), app: app, host: host, address: "192.0.2.1", port: 443, proto: .tcp, direction: .outbound,
                        startedAt: Date(timeIntervalSinceReferenceDate: offset), state: state, reason: reason)
        flow.bytesIn = bytes
        return LogEntry(flow: flow, now: flow.startedAt)
    }
    let entries = [
        entry(browser, host: "a.example.com", state: .allowed, reason: .rule, bytes: 100, at: 10),
        entry(browser, host: "b.example.com", state: .blocked, reason: .rule, at: 30),
        entry(browser, host: "a.example.com", state: .allowed, reason: .defaultAction, bytes: 50, at: 20),
        entry(mail, host: "imap.example.com", state: .allowed, reason: .alertTimeout, at: 40),
    ]
    let summary = AppActivity.summarize(entries)
    expect(summary.map(\.key) == [mail.key, browser.key], "the most recently active app comes first")
    let web = summary[1]
    expect(web.allowed == 2 && web.blocked == 1 && web.bytes == 150 && web.hosts.count == 2, "totals per app")
    expect(web.lastSeen == Date(timeIntervalSinceReferenceDate: 30), "the last activity is the newest entry")
    expect(entries.map(\.needsReview) == [false, false, true, true], "allowed without a rule needs review")
    var filter = LogFilter()
    filter.needsReview = true
    expect(LogStore(entries: entries).filtered(filter).count == 2, "the log can show only what needs review")

    expect(AppPolicy.of(appKey: browser.key, in: []) == .ask, "no rule: ask")
    expect(AppPolicy.of(appKey: browser.key, in: [Rule(app: browser, action: .allow)]) == .always(.allow), "one blanket rule")
    expect(AppPolicy.of(appKey: browser.key, in: [Rule(app: browser, action: .allow), Rule(app: browser, action: .block)]) == .always(.block),
           "block wins between blanket rules")
    expect(AppPolicy.of(appKey: browser.key, in: [Rule(app: browser, action: .allow), Rule(app: browser, action: .block, target: .host("x.example.com"))])
        == .custom(rules: 2), "exceptions make it custom")
    expect(AppPolicy.of(appKey: browser.key, in: [Rule(app: mail, action: .block), Rule(app: nil, action: .block)]) == .ask, "other apps' rules do not count")
    var temporary = Rule(app: browser, action: .allow)
    temporary.lifetime = .untilQuit
    expect(!temporary.coversWholeApp && AppPolicy.of(appKey: browser.key, in: [temporary]) == .custom(rules: 1), "temporary rules are not a lasting policy")
}

section("Monitoring") {
    func watching(_ rules: [Rule], silent: Bool = false, defaultAction: RuleAction = .allow, blockAll: Bool = false,
                  lists: [Blocklist] = []) -> RuleEngine {
        RuleEngine(config: FilterConfig(rules: rules, defaultAction: defaultAction, isSilent: silent, isBlockAll: blockAll, isMonitoring: true),
                   blocklists: lists)
    }
    let block = Rule(app: browser, action: .block, target: .domain("example.com"))
    let allow = Rule(app: mail, action: .allow)

    let blocked = watching([block, allow]).evaluate(request())
    expect(blocked.action == .allow && blocked.wouldBlock, "a block rule only marks the connection while monitoring")
    expect(blocked.reason == .rule && blocked.ruleID == block.id, "the rule that would have blocked is still named")
    let allowed = watching([block, allow]).evaluate(request(mail))
    expect(allowed.action == .allow && !allowed.wouldBlock && allowed.ruleID == allow.id, "allow rules behave as usual")

    let unknown = watching([]).evaluate(request())
    expect(unknown.action == .allow && unknown.reason == .monitoring && !unknown.wouldBlock, "nobody is asked while monitoring")
    let byDefault = watching([], silent: true, defaultAction: .block).evaluate(request())
    expect(byDefault.action == .allow && byDefault.wouldBlock && byDefault.reason == .defaultAction, "a blocking default is only recorded")

    let list = Blocklist(name: "Ads", hosts: ["ads.example.org"])
    let listed = watching([], lists: [list]).evaluate(request(host: "ads.example.org"))
    expect(listed.action == .allow && listed.wouldBlock && listed.blocklistID == list.id, "a blocklist only marks the connection")

    let everything = watching([allow], blockAll: true).evaluate(request(mail))
    expect(everything.action == .block && everything.reason == .blockAll && !everything.wouldBlock, "Block All still blocks while monitoring")

    var once = Rule(app: browser, action: .block)
    once.lifetime = .once
    var consuming = watching([once])
    expect(consuming.decide(request()).wouldBlock && consuming.config.rules.isEmpty, "a one-time rule is still used up")

    let plain = engine([block]).evaluate(request())
    expect(plain.action == .block && !plain.wouldBlock, "with monitoring off the same rule blocks")

    var flow = Flow(id: UUID(), app: browser, host: "www.example.com", address: "93.184.216.34", port: 443, proto: .tcp,
                    direction: .outbound, startedAt: Date(), state: .allowed, reason: .rule)
    flow.wouldBlock = true
    let marked = LogEntry(flow: flow, now: Date())
    expect(marked.wouldBlock == true && !marked.needsReview, "the log keeps the mark, and a marked entry is not also up for review")
    flow.wouldBlock = nil
    flow.reason = .monitoring
    expect(LogEntry(flow: flow, now: Date()).needsReview, "what had no rule while monitoring is up for review")
    var log = LogStore()
    log.append(marked)
    log.append(LogEntry(flow: flow, now: Date()))
    expect(log.filtered(LogFilter(wouldBlock: true)) == [marked], "the log can show only what would be blocked")
    expect(LogStore.decodeLines(LogStore.encodeLines(log.entries)).first?.wouldBlock == true, "the mark survives saving")

    let old = Data(#"{"rules":[],"defaultAction":"block","isSilent":true,"isBlockAll":false,"isPaused":false,"alertTimeout":20}"#.utf8)
    let loaded = IPCCoding.decode(FilterConfig.self, from: old)
    expect(loaded?.isMonitoring == false && loaded?.defaultAction == .block && loaded?.alertTimeout == 20, "a configuration saved before monitoring still loads")
    let config = FilterConfig(rules: [block], isMonitoring: true)
    expect(IPCCoding.decode(FilterConfig.self, from: IPCCoding.encode(config)) == config, "monitoring survives the trip to the filter")
    let status = FilterStatus(startedAt: Date(), rules: 3, blocklistHosts: 10, waiting: 1, open: 2, handled: 40, configAppliedAt: Date(), isMonitoring: true)
    expect(IPCCoding.decode(FilterStatus.self, from: IPCCoding.encode(status)) == status, "the filter's status survives the trip back")
}

section("Export without addresses") {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func entry(_ host: String?, _ address: String) -> LogEntry {
        LogEntry(flow: Flow(id: UUID(), app: browser, host: host, address: address, port: 443, proto: .tcp, direction: .outbound,
                            startedAt: start, state: .allowed, reason: .rule), now: start)
    }
    let entries = [entry("api.example.com", "93.184.216.34"), entry("cdn.example.com", "93.184.216.35"),
                   entry("api.example.com", "93.184.216.34"), entry(nil, "2001:db8::7"), entry(nil, "93.184.216.35")]
    let hidden = LogStore.csv(entries, hidingAddresses: true)
    let rows = hidden.split(separator: "\n").dropFirst().map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    expect(rows.count == 5, "every entry is still exported")
    expect(!hidden.contains("example.com") && !hidden.contains("93.184") && !hidden.contains("2001:db8"), "no host or address is left in the file")
    expect(rows[0][2] == "host-1" && rows[1][2] == "host-2" && rows[2][2] == "host-1", "the same host always gets the same stand-in")
    expect(rows[0][3] == "address-1" && rows[1][3] == "address-2" && rows[2][3] == "address-1", "the same address always gets the same stand-in")
    expect(rows[3][2] == "address-3" && rows[3][3] == "address-3", "an entry without a host name shows its address stand-in twice")
    expect(rows[4][2] == "address-2", "an address seen before keeps its stand-in when it appears as the host")
    expect(rows[0][1] == "Browser" && rows[0][4] == "443" && rows[0].last == "false", "the other columns are untouched")
    let open = LogStore.csv(entries)
    expect(open.contains("api.example.com") && open.contains("93.184.216.34"), "the normal export keeps hosts and addresses")
    expect(open.split(separator: "\n").allSatisfy { $0.split(separator: ",", omittingEmptySubsequences: false).count == 13 }, "every line has all thirteen columns")
}

section("Texts") {
    expect(Set(Strings.table.keys) == Set(L.allCases), "every key has an entry")
    func placeholders(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(\\d+\\$)?(@|ld)")
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }.sorted()
    }
    let forbidden = ["tela", "configurações", "arquivo", "conexão", "conexões", "senha", "baixar", "salvar", "usuário", "deletar"]
    for key in L.allCases {
        let english = Strings.text(key, .en), portuguese = Strings.text(key, .pt)
        expect(!english.trimmingCharacters(in: .whitespaces).isEmpty, "\(key.rawValue) has English text")
        expect(!portuguese.trimmingCharacters(in: .whitespaces).isEmpty, "\(key.rawValue) has Portuguese text")
        expect(placeholders(english) == placeholders(portuguese), "\(key.rawValue) has the same placeholders in both languages")
        let words = portuguese.lowercased().components(separatedBy: CharacterSet.letters.inverted)
        for word in forbidden where words.contains(word) {
            expect(false, "\(key.rawValue) uses “\(word)”, which is not Portuguese from Portugal")
        }
    }
    expect(Language.matching(preferred: ["pt-PT", "en"]) == .pt && Language.matching(preferred: ["pt-BR"]) == .pt, "Portuguese systems start in Portuguese")
    expect(Language.matching(preferred: ["fr-FR", "pt-PT"]) == .en && Language.matching(preferred: []) == .en, "anything else starts in English")
}

print(failures == 0 ? "All \(checks) checks passed." : "\(failures) of \(checks) checks failed.")
exit(failures == 0 ? 0 : 1)
