import AppKit
import SwiftUI

/// The connection alerts, one card per app, newest request on top of the rest.
struct AlertStackView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// True in the floating panel, false in the toolbar popover.
    let isInPanel: Bool

    private struct AppGroup: Identifiable {
        let app: AppIdentity
        var flows: [Flow]
        var id: String { app.key }
    }

    var body: some View {
        let groups = grouped
        // The floating panel stays small; the popover in the window has room for one more.
        let limit = isInPanel ? 2 : 3
        VStack(spacing: Theme.Space.m) {
            if groups.isEmpty, !isInPanel {
                VStack(spacing: Theme.Space.s) {
                    Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(Theme.allowed)
                    Text(L.alertsNoneTitle.t).font(.fwHeadline)
                    Text(model.saved.isSilent ? L.alertsNoneSilent.t : L.alertsNoneText.t)
                        .font(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(Theme.Space.xl)
                .accessibilityIdentifier("alerts-empty")
            }
            ForEach(Array(groups.prefix(limit).enumerated()), id: \.element.id) { index, group in
                AlertCard(app: group.app, flows: group.flows, isFirst: index == 0, isInPanel: isInPanel)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .scale(scale: 0.92).combined(with: .opacity)))
            }
            if groups.count > limit {
                Text(L.alertsMore.f(groups.count - limit))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.ultraThinMaterial))
            }
        }
        .padding(isInPanel ? Theme.Space.l : Theme.Space.m)
        .frame(maxWidth: .infinity, maxHeight: isInPanel ? .infinity : nil, alignment: .top)
        .tint(Theme.brand)
        .animation(.fw(reduceMotion), value: groups.map(\.id))
    }

    private var grouped: [AppGroup] {
        var order: [String] = []
        var byKey: [String: AppGroup] = [:]
        for flow in model.alerts {
            if byKey[flow.app.key] == nil { order.append(flow.app.key) }
            byKey[flow.app.key, default: AppGroup(app: flow.app, flows: [])].flows.append(flow)
        }
        return order.compactMap { byKey[$0] }
    }
}

private struct AlertCard: View {
    @Environment(AppModel.self) private var model
    let app: AppIdentity
    let flows: [Flow]
    let isFirst: Bool
    let isInPanel: Bool
    @State private var duration = AlertDuration.forever
    @State private var scope = AlertScope.domain

    var body: some View {
        if let flow = flows.first {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    AppIconView(app: app, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.fwHeadline).foregroundStyle(Theme.text).lineLimit(1)
                        Text((flow.direction == .outbound ? L.alertWantsOut : L.alertWantsIn).t)
                            .font(.callout)
                            .foregroundStyle(Theme.textSecondary)
                        Text(verbatim: "\(flow.displayHost):\(flow.port) · \(flow.proto.label)")
                            .font(.system(.callout, design: .monospaced).weight(.medium))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("alert-destination")
                        if flows.count > 1 {
                            Text(L.alertMoreFlows.f(flows.count - 1)).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                    CountdownRing(deadline: model.alertDeadline(flow), total: model.saved.config.decisionTimeout(for: flow.proto))
                }
                insight(for: flow)
                signature
                HStack(spacing: Theme.Space.s) {
                    Picker(L.alertDuration.t, selection: $duration) {
                        Text(L.lifetimeOnce.t).tag(AlertDuration.once)
                        Text(L.lifetime15.t).tag(AlertDuration.minutes15)
                        Text(L.lifetime1h.t).tag(AlertDuration.hour)
                        Text(L.lifetimeUntilQuit.t).tag(AlertDuration.untilQuit)
                        Text(L.lifetimeForever.t).tag(AlertDuration.forever)
                    }
                    .accessibilityIdentifier("alert-duration")
                    Picker(L.alertScope.t, selection: $scope) {
                        Text(L.scopeAny.t).tag(AlertScope.anyDestination)
                        Text(L.scopeDomain.f(flow.host.map(HostName.parentDomain) ?? flow.address)).tag(AlertScope.domain)
                        Text(L.scopeHostPort.t).tag(AlertScope.hostAndPort)
                    }
                    .disabled(duration == .once)
                    .accessibilityIdentifier("alert-scope")
                }
                .labelsHidden()
                .controlSize(.small)
                HStack(spacing: Theme.Space.s) {
                    Text(L.alertDefaultNote.f(model.activeProfile.defaultAction.label.lowercased()))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                    Spacer(minLength: Theme.Space.s)
                    button(.block)
                    button(.allow)
                }
            }
            .padding(Theme.Space.l)
            .fwCard(translucent: isInPanel, tint: Theme.pending)
            .shadow(color: .black.opacity(isInPanel ? 0.35 : 0), radius: 20, y: 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L.alertAccessibility.f(app.name, flow.displayHost))
        }
    }

    /// What the connection seems to be and what blocking it may cost, worked out locally.
    private func insight(for flow: Flow) -> some View {
        let kind = InsightText.kind(of: flow)
        return HStack(alignment: .top, spacing: Theme.Space.s) {
            Image(systemName: InsightText.symbol(kind))
                .font(.callout)
                .foregroundStyle(kind == .tracking ? Theme.pending : Theme.signal)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(InsightText.summary(kind)).font(.callout).foregroundStyle(Theme.text)
                Text(InsightText.cost(kind)).font(.caption).foregroundStyle(Theme.textSecondary)
                if flow.proto != .tcp, model.saved.alertTimeout > FilterConfig.datagramDecisionLimit {
                    Text(L.alertUdpNote.t).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.s)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).fill(Theme.text.opacity(0.05)))
        .help(L.insightNote.t)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("alert-insight")
    }

    @ViewBuilder
    private var signature: some View {
        if app.isSigned {
            Label(L.alertSigned.f(app.signingID, app.teamID ?? "–"), systemImage: "checkmark.seal.fill")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        } else {
            Label(L.unsignedWarning.t, systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.pending)
        }
    }

    private func button(_ action: RuleAction) -> some View {
        let control = Button {
            answer(action)
        } label: {
            Label(action.label, systemImage: Theme.symbol(for: action))
        }
        .buttonStyle(.fw(action == .allow ? .positive : .destructive, compact: true))
        .accessibilityIdentifier(action == .allow ? "alert-allow" : "alert-block")
        // Only the first card owns the shortcuts, so they are never ambiguous.
        return Group {
            if isFirst {
                control.keyboardShortcut(action == .allow ? .return : .delete, modifiers: .command)
                    .help(action == .allow ? L.alertAllowHelp.t : L.alertBlockHelp.t)
            } else {
                control
            }
        }
    }

    private func answer(_ action: RuleAction) {
        guard let first = flows.first else { return }
        model.answer(first, action: action, duration: duration, scope: scope)
        // "Once" covers everything this app is asking for right now; a rule settles the rest by itself.
        if duration == .once {
            for flow in flows.dropFirst() { model.answer(flow, action: action, duration: .once, scope: scope) }
        }
    }
}

/// A floating panel in the corner of the screen that shows alerts without taking keyboard focus.
@MainActor
final class AlertPanelController {
    private let model: AppModel
    private var panel: NSPanel?

    init(model: AppModel) {
        self.model = model
    }

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    func sync() {
        // Alerts wait while the opening presentation or the setup guide has the window.
        if model.alerts.isEmpty || model.isIntroVisible || model.isSetupVisible {
            // Leave time for the last card to animate away.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(450))
                guard let self, model.alerts.isEmpty || model.isIntroVisible || model.isSetupVisible else { return }
                self.panel?.orderOut(nil)
            }
            return
        }
        let shown = panel ?? makePanel()
        panel = shown
        position(shown)
        if !shown.isVisible { shown.orderFrontRegardless() }
    }

    private func makePanel() -> NSPanel {
        let panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 640),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityTitle("FilterWall")
        let root = AlertStackView(isInPanel: true)
            .environment(model)
            .environment(\.locale, Localizer.shared.locale)
        panel.contentView = NSHostingView(rootView: root)
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let height = min(640, visible.height - 20)
        panel.setFrame(NSRect(x: visible.maxX - 420 - 8, y: visible.maxY - height - 4, width: 420, height: height), display: true)
    }
}
