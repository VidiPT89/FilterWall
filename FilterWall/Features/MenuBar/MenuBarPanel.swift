import SwiftUI

/// The menu bar icon. Its symbol follows the state of the protection.
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            if model.isDemo { Text(L.demoBadge.t) }
        }
        .accessibilityLabel("FilterWall, " + status)
    }

    private var symbol: String {
        switch model.protection {
        case .blockAll: "lock.shield.fill"
        case .monitoring: "eye"
        case .paused: "shield.slash"
        case .protected: model.isDemo ? "shield.lefthalf.filled" : "checkmark.shield.fill"
        }
    }

    private var status: String {
        switch model.protection {
        case .blockAll: L.statusBlockAll.t
        case .monitoring: L.statusMonitoring.t
        case .paused: L.statusPaused.t
        case .protected: model.isDemo ? L.statusDemo.t : L.statusProtected.t
        }
    }
}

/// The companion window under the menu bar icon.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isConfirmingUnblock = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header
            traffic
            recent
            Divider()
            controls
            Divider()
            HStack {
                Button(L.menuOpen.t) { openMain() }
                    .buttonStyle(.fw(.primary, compact: true))
                    .accessibilityIdentifier("menubar-open")
                Button(L.menuSettings.t) {
                    NSApp.activate()
                    openSettings()
                }
                .buttonStyle(.fw(.secondary, compact: true))
                Spacer()
                Button(L.menuQuit.t) { NSApp.terminate(nil) }
                    .buttonStyle(.fw(.quiet, compact: true))
            }
        }
        .padding(Theme.Space.l)
        .frame(width: 340)
        .background(Theme.background)
        .tint(Theme.brand)
        .confirmationDialog(L.blockAllConfirmTitle.t, isPresented: $isConfirmingUnblock) {
            Button(L.blockAllConfirmButton.t) { model.setBlockAll(false) }
            Button(L.cancel.t, role: .cancel) {}
        } message: {
            Text(L.blockAllConfirmMessage.t)
        }
    }

    private func openMain() {
        openWindow(id: WindowID.main)
        NSApp.activate()
    }

    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            ShieldMark(mode: shieldMode, isAnimated: false).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "FilterWall").font(.system(.headline, design: .rounded, weight: .bold))
                Text(status).font(.callout.weight(.medium)).foregroundStyle(statusColor)
            }
            Spacer()
            if model.isDemo { DemoBadge() }
        }
    }

    private var shieldMode: ShieldMark.Mode {
        switch model.protection {
        case .protected: .protected
        case .monitoring: .watching
        case .paused: .paused
        case .blockAll: .blockAll
        }
    }

    private var status: String {
        switch model.protection {
        case .blockAll: L.statusBlockAll.t
        case .monitoring: L.statusMonitoring.t
        case .paused: model.pauseRemaining.map { L.statusPausedFor.f(Format.clock($0)) } ?? L.statusPaused.t
        case .protected: model.isDemo ? L.statusDemo.t : L.statusProtected.t
        }
    }

    private var statusColor: Color {
        switch model.protection {
        case .blockAll: Theme.blocked
        case .monitoring: Theme.signal
        case .paused: Theme.pending
        case .protected: model.isDemo ? Theme.pending : Theme.allowed
        }
    }

    private var traffic: some View {
        let samples = model.stats.samples(.minute, now: model.now)
        let rate = model.stats.currentRate(now: model.now)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Sparkline(values: samples.map { Double($0.bytesIn + $0.bytesOut) }, color: Theme.signal)
                .frame(height: 44)
            HStack {
                Label(Format.rate(rate.bytesIn), systemImage: "arrow.down").foregroundStyle(Theme.signal)
                Label(Format.rate(rate.bytesOut), systemImage: "arrow.up").foregroundStyle(Theme.amber)
                Spacer()
                Label(Format.count(model.stats.blockedToday), systemImage: "xmark.octagon.fill").foregroundStyle(Theme.blocked)
                    .help(L.dashBlockedToday.t)
            }
            .font(.caption.weight(.semibold).monospacedDigit())
        }
        .padding(Theme.Space.m)
        .fwCard(radius: Theme.Radius.medium)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.chartTraffic.t)
        .accessibilityValue(Format.rate(rate.bytesIn) + ", " + Format.rate(rate.bytesOut))
    }

    private var recent: some View {
        let flows = Array(model.flows.suffix(4).reversed())
        return VStack(alignment: .leading, spacing: 6) {
            Text(L.dashRecent.t.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            if flows.isEmpty {
                Text(L.connectionsEmptyText.t).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            ForEach(flows) { flow in
                HStack(spacing: Theme.Space.s) {
                    AppIconView(app: flow.app, size: 18)
                    Text(flow.app.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(flow.displayHost).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    VerdictBadge(state: flow.state, isCompact: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.flowAccessibility.f(flow.app.name, flow.displayHost, flow.port, flow.state.label))
            }
        }
        .animation(.fw(reduceMotion), value: flows.map(\.id))
    }

    private var controls: some View {
        VStack(spacing: Theme.Space.s) {
            HStack {
                Text(L.profile.t)
                Spacer()
                Picker(L.profile.t, selection: Binding(get: { model.activeProfile.id }, set: { model.selectProfile($0) })) {
                    ForEach(model.saved.profiles) { Text($0.displayName).tag($0.id) }
                }
                .labelsHidden()
                .fixedSize()
            }
            Toggle(L.silentMode.t, isOn: Binding(get: { model.saved.isSilent }, set: { model.setSilent($0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                PauseMenu()
                if !model.alerts.isEmpty {
                    Button(L.alertsPending.f(model.alerts.count)) { openMain() }
                        .buttonStyle(.fw(.secondary, compact: true))
                }
                Spacer()
                BlockAllButton(isConfirming: $isConfirmingUnblock)
            }
        }
        .font(.callout)
    }
}
