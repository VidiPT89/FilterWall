import SwiftUI

/// The first-run guide: what the app does, turning the filter on and choosing how it behaves.
struct SetupGuideView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.welcome
    @State private var isForward = true

    enum Step: Int, CaseIterable {
        case welcome, privacy, systemExtension, filter, behaviour, done
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            LinearGradient(colors: [Theme.brand.opacity(0.10), .clear, Theme.signal.opacity(0.08)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: Theme.Space.xl) {
                progressDots
                Spacer(minLength: 0)
                Group {
                    switch step {
                    case .welcome: welcome
                    case .privacy: privacy
                    case .systemExtension: systemExtension
                    case .filter: filter
                    case .behaviour: behaviour
                    case .done: done
                    }
                }
                .frame(maxWidth: 620)
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .opacity.combined(with: .offset(x: isForward ? 40 : -40)),
                    removal: .opacity.combined(with: .offset(x: isForward ? -40 : 40))))
                Spacer(minLength: 0)
                footer
            }
            .padding(Theme.Space.xxl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup-guide")
        .onChange(of: model.extensionManager.status) { _, status in
            // Move on by itself once macOS reports the approval.
            if step == .systemExtension, status == .filterDisabled || status == .active { go(to: .filter) }
            if step == .filter, status == .active { go(to: .behaviour) }
        }
    }

    private func go(to new: Step) {
        isForward = new.rawValue > step.rawValue
        withAnimation(.fw(reduceMotion)) { step = new }
    }

    private var progressDots: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.stroke))
                    .frame(width: item == step ? 30 : 10, height: 6)
            }
        }
        .animation(.fw(reduceMotion), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.setupProgress.f(step.rawValue + 1, Step.allCases.count))
    }

    private var footer: some View {
        HStack {
            Button(L.setupExploreDemo.t) { model.finishSetup() }
                .buttonStyle(.fwQuiet)
                .accessibilityIdentifier("setup-demo")
            Spacer()
            if step != .welcome {
                Button(L.back.t) { go(to: Step(rawValue: step.rawValue - 1) ?? .welcome) }
                    .buttonStyle(.fwSecondary)
            }
            Button(step == .done ? L.setupFinish.t : L.next.t) {
                if step == .done {
                    model.finishSetup()
                } else {
                    go(to: Step(rawValue: step.rawValue + 1) ?? .done)
                }
            }
            .buttonStyle(.fwPrimary)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("setup-next")
        }
    }

    private func page<Art: View, Extra: View>(_ title: String, _ message: String, @ViewBuilder art: () -> Art,
                                               @ViewBuilder extra: () -> Extra = { EmptyView() }) -> some View {
        VStack(spacing: Theme.Space.l) {
            art().frame(height: 150)
            Text(title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.title3)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            extra()
        }
    }

    private func artSymbol(_ name: String, color: Color = Theme.brand) -> some View {
        ZStack {
            Circle().fill(color.opacity(0.12)).frame(width: 130, height: 130)
            Image(systemName: name)
                .font(.system(size: 58, weight: .medium))
                .foregroundStyle(color)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
        }
    }

    private var welcome: some View {
        page(L.setupWelcomeTitle.t, L.setupWelcomeText.t) {
            ShieldMark().frame(width: 150, height: 150)
        }
    }

    private var privacy: some View {
        page(L.setupPrivacyTitle.t, L.setupPrivacyText.t) {
            artSymbol("eye.slash.fill", color: Theme.signal)
        } extra: {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                bullet("list.bullet.rectangle.portrait.fill", L.setupPrivacyPoint1.t)
                bullet("hand.raised.fill", L.setupPrivacyPoint2.t)
                bullet("internaldrive.fill", L.setupPrivacyPoint3.t)
            }
            .padding(Theme.Space.l)
            .fwCard()
        }
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.brand)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var systemExtension: some View {
        let manager = model.extensionManager
        return page(L.setupExtensionTitle.t, L.setupExtensionText.t) {
            artSymbol("puzzlepiece.extension.fill")
        } extra: {
            VStack(spacing: Theme.Space.m) {
                ExtensionStatusRow()
                switch manager.status {
                case .unavailable:
                    Text(L.setupUnavailable.t).font(.callout).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                case .wrongLocation:
                    Text(L.setupMoveText.t).font(.callout).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                    Button(L.setupMoveButton.t) {
                        if !manager.moveToApplications() { manager.revealForMoving() }
                    }
                    .buttonStyle(.fwSecondary)
                case .needsApproval:
                    Text(L.setupApprovalPath.t)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center)
                    Button(L.setupOpenSettings.t) { manager.openSystemSettings() }.buttonStyle(.fwSecondary)
                case .active, .filterDisabled:
                    EmptyView()
                default:
                    Button(L.setupActivate.t) { manager.activate() }
                        .buttonStyle(.fwSecondary)
                        .disabled(manager.isBusy)
                }
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity)
            .fwCard()
        }
    }

    private var filter: some View {
        let manager = model.extensionManager
        return page(L.setupFilterTitle.t, L.setupFilterText.t) {
            artSymbol("line.3.horizontal.decrease.circle.fill", color: Theme.amber)
        } extra: {
            VStack(spacing: Theme.Space.m) {
                ExtensionStatusRow()
                if manager.status == .filterDisabled {
                    Button(L.setupAllowFilter.t) { manager.enableFilter() }
                        .buttonStyle(.fwSecondary)
                        .disabled(manager.isBusy)
                }
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity)
            .fwCard()
        }
    }

    private var behaviour: some View {
        page(L.setupBehaviourTitle.t, L.setupBehaviourText.t) {
            artSymbol("slider.horizontal.3", color: Theme.signal)
        } extra: {
            VStack(spacing: Theme.Space.l) {
                FormRow(title: L.profile.t) {
                    Picker(L.profile.t, selection: Binding(get: { model.activeProfile.id }, set: { model.selectProfile($0) })) {
                        ForEach(model.saved.profiles) { Text($0.displayName).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                FormRow(title: L.defaultAction.t, detail: L.defaultActionHelp.t) {
                    DefaultActionPicker()
                }
                FormRow(title: L.silentMode.t, detail: L.silentModeHelp.t) {
                    Toggle(L.silentMode.t, isOn: Binding(get: { model.saved.isSilent }, set: { model.setSilent($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                FormRow(title: L.monitorMode.t, detail: L.monitorModeHelp.t) {
                    Toggle(L.monitorMode.t, isOn: Binding(get: { model.isMonitoring }, set: { model.setMonitoring($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .accessibilityIdentifier("setup-monitor")
                }
            }
            .padding(Theme.Space.l)
            .fwCard()
        }
    }

    private var done: some View {
        page(L.setupDoneTitle.t, model.isDemo ? L.setupDoneDemoText.t : L.setupDoneText.t) {
            artSymbol("checkmark.seal.fill", color: Theme.allowed)
        }
    }
}

/// Allow or block, as a segmented choice.
struct DefaultActionPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker(L.defaultAction.t, selection: Binding(get: { model.activeProfile.defaultAction }, set: { model.setDefaultAction($0) })) {
            ForEach(RuleAction.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("default-action")
    }
}

/// One line that says where the system extension and the filter stand.
struct ExtensionStatusRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.extensionManager.status
        HStack(spacing: Theme.Space.m) {
            if model.extensionManager.isBusy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: symbol(status)).foregroundStyle(color(status))
            }
            Text(Self.text(status)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout.weight(.medium))
        .accessibilityElement(children: .combine)
    }

    static func text(_ status: ExtensionManager.Status) -> String {
        switch status {
        case .unavailable: L.extUnavailable.t
        case .wrongLocation: L.extWrongLocation.t
        case .notInstalled: L.extNotInstalled.t
        case .activating: L.extActivating.t
        case .needsApproval: L.extNeedsApproval.t
        case .filterDisabled: L.extFilterDisabled.t
        case .active: L.extActive.t
        case .failed(let message): L.extFailed.f(message)
        }
    }

    private func symbol(_ status: ExtensionManager.Status) -> String {
        switch status {
        case .active: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .needsApproval, .filterDisabled, .activating: "hourglass.circle.fill"
        case .unavailable, .wrongLocation, .notInstalled: "circle.dashed"
        }
    }

    private func color(_ status: ExtensionManager.Status) -> Color {
        switch status {
        case .active: Theme.allowed
        case .failed: Theme.blocked
        case .needsApproval, .filterDisabled, .activating: Theme.pending
        case .unavailable, .wrongLocation, .notInstalled: Theme.inactive
        }
    }
}
