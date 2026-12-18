import Charts
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var range = TrafficRange.minute
    @State private var isConfirmingUnblock = false
    /// The width the dashboard has, so its top row can stack when the window is narrow.
    @State private var width: CGFloat = 1200

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.l) {
                if model.isDemo { DemoBanner() }
                if model.isOutOfSync { SyncBanner() }
                if model.isMonitoring {
                    MonitorBanner(count: model.wouldBlockCount)
                } else if model.reviewCount > 0 {
                    ReviewBanner(count: model.reviewCount)
                }
                if width < Self.narrowWidth {
                    hero.frame(minHeight: 230)
                    statTiles
                } else {
                    HStack(alignment: .top, spacing: Theme.Space.l) {
                        hero
                        statTiles.frame(maxWidth: 400)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if width < Self.narrowWidth {
                    orbitCard.frame(height: 380)
                    RankingCard(title: L.dashTopApps.t, items: topApps, isApps: true).frame(height: 300)
                } else {
                    HStack(alignment: .top, spacing: Theme.Space.l) {
                        orbitCard
                        RankingCard(title: L.dashTopApps.t, items: topApps, isApps: true).frame(width: 300)
                    }
                    .frame(height: 380)
                }
                TrafficChartCard(range: $range)
                HStack(alignment: .top, spacing: Theme.Space.l) {
                    VerdictChartCard(range: range)
                    RankingCard(title: L.dashTopHosts.t, items: topHosts, isApps: false)
                }
                .frame(height: 300)
                if width < Self.narrowWidth {
                    recentCard
                    blockedCard
                } else {
                    HStack(alignment: .top, spacing: Theme.Space.l) {
                        recentCard
                        blockedCard.frame(width: 360)
                    }
                }
            }
            .padding(Theme.Space.xl)
            .frame(maxWidth: 1500)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .confirmationDialog(L.blockAllConfirmTitle.t, isPresented: $isConfirmingUnblock) {
            Button(L.blockAllConfirmButton.t) { model.setBlockAll(false) }
                .accessibilityIdentifier("confirm-unblock")
            Button(L.cancel.t, role: .cancel) {}
        } message: {
            Text(L.blockAllConfirmMessage.t)
        }
    }

    private var rangeStart: Date {
        model.now.addingTimeInterval(-range.bucket * Double(range.capacity))
    }

    private var recentEntries: some Sequence<LogEntry> {
        let since = rangeStart
        return model.log.entries.reversed().prefix { $0.date >= since }
    }

    private var topApps: [RankedItem] { UsageRanking.topApps(recentEntries, since: rangeStart, limit: 6) }
    private var topHosts: [RankedItem] { UsageRanking.topHosts(recentEntries, since: rangeStart, limit: 6) }

    // MARK: Hero

    private var hero: some View {
        let protection = model.protection
        let color: Color = switch protection {
        case .protected: model.isDemo ? Theme.pending : Theme.allowed
        case .monitoring: Theme.signal
        case .paused: Theme.pending
        case .blockAll: Theme.blocked
        }
        let mark: ShieldMark.Mode = switch protection {
        case .protected: .protected
        case .monitoring: .watching
        case .paused: .paused
        case .blockAll: .blockAll
        }
        return HStack(spacing: Theme.Space.xl) {
            ShieldMark(mode: mark)
                .frame(width: 132, height: 132)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label(heroTitle, systemImage: heroSymbol)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("protection-status")
                Text(heroText)
                    .font(.body)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Theme.Space.s) {
                    Chip(text: model.activeProfile.displayName, symbol: model.activeProfile.symbol, color: Theme.brand)
                    Chip(text: L.dashDefault.f(model.activeProfile.defaultAction.label),
                         symbol: Theme.symbol(for: model.activeProfile.defaultAction),
                         color: Theme.color(for: model.activeProfile.defaultAction))
                    if model.saved.isSilent { Chip(text: L.silentMode.t, symbol: "bell.slash.fill") }
                }
                .padding(.top, 2)
                Spacer(minLength: Theme.Space.s)
                HStack(spacing: Theme.Space.m) {
                    BlockAllButton(isConfirming: $isConfirmingUnblock, isLarge: true)
                    PauseMenu(isLarge: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fwCard(tint: protection == .blockAll ? Theme.blocked : nil)
        .animation(.fw(reduceMotion), value: protection)
    }

    private var heroTitle: String {
        switch model.protection {
        case .protected: model.isDemo ? L.statusDemo.t : L.statusProtected.t
        case .monitoring: L.statusMonitoring.t
        case .paused: L.statusPaused.t
        case .blockAll: L.statusBlockAll.t
        }
    }

    private var heroSymbol: String {
        switch model.protection {
        case .protected: model.isDemo ? "theatermasks.fill" : "checkmark.shield.fill"
        case .monitoring: "eye.circle.fill"
        case .paused: "pause.circle.fill"
        case .blockAll: "lock.shield.fill"
        }
    }

    private var heroText: String {
        switch model.protection {
        case .protected: model.isDemo ? L.heroDemoText.t : L.heroProtectedText.t
        case .monitoring: L.heroMonitoringText.t
        case .paused: model.pauseRemaining.map { L.heroPausedTimedText.f(Format.clock($0)) } ?? L.heroPausedText.t
        case .blockAll: L.heroBlockAllText.t
        }
    }

    /// Below this width the hero and the four tiles no longer fit side by side.
    private static let narrowWidth: CGFloat = 1060

    private var statTiles: some View {
        let rate = model.stats.currentRate(now: model.now)
        return Grid(horizontalSpacing: Theme.Space.l, verticalSpacing: Theme.Space.l) {
            GridRow {
                StatTile(title: L.dashDownload.t, value: Format.rate(rate.bytesIn), symbol: "arrow.down.circle.fill", color: Theme.signal)
                StatTile(title: L.dashUpload.t, value: Format.rate(rate.bytesOut), symbol: "arrow.up.circle.fill", color: Theme.amber)
            }
            GridRow {
                StatTile(title: L.dashAllowedToday.t, value: Format.count(model.stats.allowedToday),
                         symbol: "checkmark.circle.fill", color: Theme.allowed)
                    .accessibilityIdentifier("stat-allowed")
                StatTile(title: L.dashBlockedToday.t, value: Format.count(model.stats.blockedToday),
                         symbol: "xmark.octagon.fill", color: Theme.blocked)
                    .accessibilityIdentifier("stat-blocked")
            }
        }
        .animation(.fwSnappy, value: model.stats.allowedToday)
        .animation(.fwSnappy, value: model.stats.blockedToday)
    }

    private var orbitCard: some View {
        VStack(spacing: 0) {
            SectionHeader(title: L.orbitTitle.t, subtitle: L.orbitSubtitle.t)
                .padding([.horizontal, .top], Theme.Space.l)
            NetworkOrbitView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fwCard()
    }

    private var blockedCard: some View {
        let blocked = Array(model.log.entries.reversed().lazy.filter { $0.action == .block }.prefix(7))
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: L.dashBlockedRecent.t)
            if blocked.isEmpty {
                Text(L.dashBlockedEmpty.t).font(.callout).foregroundStyle(Theme.textSecondary).padding(.vertical, Theme.Space.l)
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    ForEach(blocked) { entry in
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: Theme.symbol(for: .block)).foregroundStyle(Theme.blocked).font(.caption)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(entry.host).font(.system(.caption, design: .monospaced).weight(.medium))
                                    .foregroundStyle(Theme.text).lineLimit(1).truncationMode(.middle)
                                Text(entry.appName + " · " + entry.reason.label).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Text(Format.time(entry.date)).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                        }
                        .transition(.fwRise(reduceMotion))
                        .accessibilityElement(children: .combine)
                    }
                }
                .animation(.fw(reduceMotion), value: blocked.map(\.id))
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fwCard()
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                SectionHeader(title: L.dashRecent.t)
                Button(L.dashSeeAll.t) { model.section = .connections }.buttonStyle(.fw(.quiet, compact: true))
            }
            let recent = Array(model.flows.suffix(7).reversed())
            if recent.isEmpty {
                Text(L.connectionsEmptyText.t).font(.callout).foregroundStyle(Theme.textSecondary).padding(.vertical, Theme.Space.l)
            } else {
                VStack(spacing: 0) {
                    ForEach(recent) { flow in
                        FlowRow(flow: flow, now: model.now)
                            .padding(.vertical, 6)
                            .transition(.fwRise(reduceMotion))
                        if flow.id != recent.last?.id { Divider().opacity(0.5) }
                    }
                }
                .animation(.fw(reduceMotion), value: recent.map(\.id))
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwCard()
    }
}

/// Says plainly that nothing real is being filtered.
/// Points at connections that were let through only because no rule covered them.
/// Shown while the filter only watches: how much it would have blocked, and the way out.
struct MonitorBanner: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "eye.circle.fill").font(.title3).foregroundStyle(Theme.signal)
            VStack(alignment: .leading, spacing: 1) {
                Text(L.monitorBannerTitle.t).font(.fwHeadline).foregroundStyle(Theme.text)
                Text(L.monitorBannerText.f(count)).font(.callout).foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Button(L.monitorShow.t) {
                model.logShowsWouldBlock = true
                model.section = .log
            }
            .buttonStyle(.fw(.secondary, compact: true))
            .disabled(count == 0)
            .accessibilityIdentifier("monitor-show")
            Button(L.monitorStart.t) { model.setMonitoring(false) }
                .buttonStyle(.fw(.primary, compact: true))
                .accessibilityIdentifier("monitor-stop")
        }
        .padding(Theme.Space.m)
        .fwCard(radius: Theme.Radius.medium, tint: Theme.signal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor-banner")
    }
}

/// Shown when a change to the rules did not reach the real filter.
struct SyncBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "exclamationmark.triangle.fill").font(.title3).foregroundStyle(Theme.blocked)
            VStack(alignment: .leading, spacing: 1) {
                Text(L.syncBannerTitle.t).font(.fwHeadline).foregroundStyle(Theme.text)
                Text(L.syncBannerText.t).font(.callout).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button(L.diagRetry.t) { model.resendToFilter() }
                .buttonStyle(.fw(.secondary, compact: true))
                .accessibilityIdentifier("sync-retry")
        }
        .padding(Theme.Space.m)
        .fwCard(radius: Theme.Radius.medium, tint: Theme.blocked)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sync-banner")
    }
}

struct ReviewBanner: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "eye.trianglebadge.exclamationmark.fill").font(.title3).foregroundStyle(Theme.signal)
            VStack(alignment: .leading, spacing: 1) {
                Text(L.dashReviewTitle.f(count)).font(.fwHeadline).foregroundStyle(Theme.text).contentTransition(.numericText())
                Text(L.dashReviewText.t).font(.callout).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button(L.dashReviewButton.t) {
                model.logShowsReview = true
                model.section = .log
            }
            .buttonStyle(.fw(.secondary, compact: true))
            .accessibilityIdentifier("review-open")
        }
        .padding(Theme.Space.m)
        .fwCard(radius: Theme.Radius.medium, tint: Theme.signal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review-banner")
    }
}

struct DemoBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "theatermasks.fill").font(.title3).foregroundStyle(Theme.pending)
            VStack(alignment: .leading, spacing: 1) {
                Text(L.demoBannerTitle.t).font(.fwHeadline).foregroundStyle(Theme.text)
                Text(L.demoExplanation.t).font(.callout).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if model.extensionManager.status != .unavailable {
                Button(L.demoEnableFilter.t) { model.isSetupVisible = true }.buttonStyle(.fw(.secondary, compact: true))
            }
        }
        .padding(Theme.Space.m)
        .fwCard(radius: Theme.Radius.medium, tint: Theme.pending)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("demo-banner")
    }
}

// MARK: Charts

struct TrafficChartCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var range: TrafficRange
    @State private var reveal = 0.0

    var body: some View {
        let samples = model.stats.samples(range, now: model.now)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                SectionHeader(title: L.chartTraffic.t, subtitle: L.chartTrafficSubtitle.t)
                Picker(L.chartRange.t, selection: $range) {
                    Text(L.rangeMinute.t).tag(TrafficRange.minute)
                    Text(L.rangeHour.t).tag(TrafficRange.hour)
                    Text(L.rangeDay.t).tag(TrafficRange.day)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("chart-range")
            }
            Chart {
                ForEach(samples) { sample in
                    AreaMark(x: .value(L.chartTime.t, sample.date), y: .value(L.dashDownload.t, Double(sample.bytesIn) * reveal),
                             series: .value("s", "in"))
                        .foregroundStyle(LinearGradient(colors: [Theme.signal.opacity(0.35), Theme.signal.opacity(0.02)],
                                                        startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value(L.chartTime.t, sample.date), y: .value(L.dashDownload.t, Double(sample.bytesIn) * reveal),
                             series: .value("s", "in"))
                        .foregroundStyle(Theme.signal)
                        .interpolationMethod(.monotone)
                    LineMark(x: .value(L.chartTime.t, sample.date), y: .value(L.dashUpload.t, Double(sample.bytesOut) * reveal),
                             series: .value("s", "out"))
                        .foregroundStyle(Theme.amber)
                        .interpolationMethod(.monotone)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel {
                        if let bytes = value.as(Double.self) { Text(Format.bytes(Int64(bytes))) }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisGridLine().foregroundStyle(Theme.stroke.opacity(0.5))
                    AxisValueLabel(format: range == .minute ? .dateTime.minute().second() : .dateTime.hour().minute())
                }
            }
            .frame(height: 190)
            .animation(range == .minute ? nil : .fwFade, value: samples)
            HStack(spacing: Theme.Space.l) {
                LegendDot(color: Theme.signal, text: L.dashDownload.t)
                LegendDot(color: Theme.amber, text: L.dashUpload.t)
            }
        }
        .padding(Theme.Space.l)
        .fwCard()
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { reveal = 1 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L.chartTraffic.t)
    }
}

struct VerdictChartCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let range: TrafficRange
    @State private var reveal = 0.0

    var body: some View {
        let samples = Self.grouped(model.stats.samples(range, now: model.now), into: 20)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: L.chartVerdicts.t, subtitle: L.chartVerdictsSubtitle.t)
            Chart {
                ForEach(samples) { sample in
                    BarMark(x: .value(L.chartTime.t, sample.date), y: .value(L.stateAllowed.t, Double(sample.allowed) * reveal),
                            width: .ratio(0.7))
                        .foregroundStyle(Theme.allowed)
                        .cornerRadius(2)
                    BarMark(x: .value(L.chartTime.t, sample.date), y: .value(L.stateBlocked.t, Double(sample.blocked) * reveal),
                            width: .ratio(0.7))
                        .foregroundStyle(Theme.blocked)
                        .cornerRadius(2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: range == .minute ? .dateTime.minute().second() : .dateTime.hour().minute())
                }
            }
            HStack(spacing: Theme.Space.l) {
                LegendDot(color: Theme.allowed, text: L.stateAllowed.t)
                LegendDot(color: Theme.blocked, text: L.stateBlocked.t)
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fwCard()
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { reveal = 1 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L.chartVerdicts.t)
    }

    /// Merges neighbouring buckets so the bars stay readable.
    static func grouped(_ samples: [TrafficSample], into count: Int) -> [TrafficSample] {
        let size = max(1, samples.count / count)
        return stride(from: 0, to: samples.count, by: size).map { start in
            let slice = samples[start..<min(start + size, samples.count)]
            var merged = TrafficSample(date: slice.first?.date ?? Date())
            for sample in slice {
                merged.allowed += sample.allowed
                merged.blocked += sample.blocked
            }
            return merged
        }
    }
}

private struct LegendDot: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}

/// A ranked list with proportional bars, for the busiest apps and destinations.
struct RankingCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let items: [RankedItem]
    let isApps: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: title)
            if items.isEmpty {
                VStack(spacing: Theme.Space.s) {
                    Image(systemName: "chart.bar.xaxis").font(.title).foregroundStyle(Theme.inactive)
                    Text(L.rankingEmpty.t).font(.callout).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let peak = max(items.map(\.connections).max() ?? 1, 1)
                VStack(spacing: Theme.Space.m) {
                    ForEach(items) { item in
                        row(item, peak: peak).transition(.fwRise(reduceMotion))
                    }
                }
                .animation(.fw(reduceMotion), value: items.map(\.id))
                Spacer(minLength: 0)
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .fwCard()
    }

    private func row(_ item: RankedItem, peak: Int) -> some View {
        Button {
            if isApps {
                model.focusedAppKey = item.key
                model.section = .connections
            }
        } label: {
            HStack(spacing: Theme.Space.m) {
                if isApps, let app = model.flows.last(where: { $0.app.key == item.key })?.app {
                    AppIconView(app: app, size: 26)
                } else {
                    Image(systemName: isApps ? "app.dashed" : "network")
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 26, height: 26)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.name).font(.callout.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(Format.count(item.connections))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .contentTransition(.numericText())
                    }
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.stroke)
                            Capsule().fill(Theme.allowed).frame(width: width * CGFloat(item.connections) / CGFloat(peak))
                            Capsule().fill(Theme.blocked).frame(width: width * CGFloat(item.blocked) / CGFloat(peak))
                        }
                    }
                    .frame(height: 4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityValue(L.rankingValue.f(item.connections, item.blocked, Format.bytes(item.bytes)))
    }
}
