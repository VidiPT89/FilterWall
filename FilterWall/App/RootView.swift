import SwiftUI

/// The window's content: the app itself, with the setup guide and the opening presentation above it.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        ZStack {
            MainView()
                .accessibilityHidden(model.isIntroVisible || model.isSetupVisible)
            if model.isSetupVisible, !model.isIntroVisible {
                SetupGuideView()
                    .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.02)))
                    .zIndex(1)
            }
            if model.isIntroVisible {
                IntroView()
                    .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.06)))
                    .zIndex(2)
            }
        }
        .frame(minWidth: 1000, minHeight: 650)
        .background(Theme.background)
        .tint(Theme.brand)
        .animation(.fw(reduceMotion), value: model.isIntroVisible)
        .animation(.fw(reduceMotion), value: model.isSetupVisible)
        .onChange(of: model.isIntroVisible) { model.onAlertsChanged?() }
        .onChange(of: model.isSetupVisible) { model.onAlertsChanged?() }
        .sheet(item: $model.ruleDraft) { draft in
            RuleEditorView(draft: draft)
        }
        .sheet(isPresented: $model.isTestingRules) {
            RuleTesterView().environment(model)
        }
        .overlay(alignment: .bottom) { NoticeToast() }
    }
}

/// A short confirmation or error that slides in at the bottom and leaves by itself.
private struct NoticeToast: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let notice = model.notice {
                HStack(spacing: Theme.Space.m) {
                    Label(notice.text, systemImage: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .symbolRenderingMode(.multicolor)
                    if notice.canUndo {
                        Button(L.undo.t) { model.undoDelete() }
                            .buttonStyle(.fw(.secondary, compact: true))
                            .accessibilityIdentifier("notice-undo")
                    }
                }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.m)
                    .fwCard(radius: Theme.Radius.medium, translucent: true, tint: notice.isError ? Theme.blocked : Theme.allowed)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
                    .padding(.bottom, Theme.Space.xl)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .id(notice.id)
                    .accessibilityIdentifier("notice")
                    .task(id: notice.id) {
                        try? await Task.sleep(for: .seconds(notice.canUndo ? 7 : 4))
                        if model.notice?.id == notice.id { model.notice = nil }
                    }
                    .onTapGesture { model.notice = nil }
            }
        }
        .animation(.fw(reduceMotion), value: model.notice)
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowingAlerts = false
    @State private var isConfirmingUnblock = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 280)
        } detail: {
            ZStack {
                Theme.background.ignoresSafeArea()
                detail
                    .id(model.section)
                    .transition(.fwRise(reduceMotion))
            }
            .animation(.fw(reduceMotion), value: model.section)
            .navigationTitle(model.section.title)
            .toolbar { toolbar }
        }
        .toolbar(model.isIntroVisible || model.isSetupVisible ? .hidden : .visible, for: .windowToolbar)
        .confirmationDialog(L.blockAllConfirmTitle.t, isPresented: $isConfirmingUnblock) {
            Button(L.blockAllConfirmButton.t) { model.setBlockAll(false) }
                .accessibilityIdentifier("confirm-unblock")
            Button(L.cancel.t, role: .cancel) {}
        } message: {
            Text(L.blockAllConfirmMessage.t)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.section {
        case .dashboard: DashboardView()
        case .connections: ConnectionsView()
        case .apps: AppsView()
        case .rules: RulesView()
        case .log: LogView()
        case .blocklists: BlocklistsView()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.isDemo {
            ToolbarItem(placement: .navigation) { DemoBadge() }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                isShowingAlerts.toggle()
            } label: {
                Label(L.alertsPending.f(model.alerts.count), systemImage: model.alerts.isEmpty ? "bell" : "bell.badge.fill")
                    .symbolRenderingMode(.multicolor)
                    .symbolEffect(.bounce, value: model.alerts.count)
            }
            .help(L.alertsPending.f(model.alerts.count))
            .accessibilityIdentifier("toolbar-alerts")
            .popover(isPresented: $isShowingAlerts, arrowEdge: .bottom) {
                AlertStackView(isInPanel: false)
                    .frame(width: 400)
                    .frame(minHeight: 120)
                    .environment(model)
            }

            Toggle(isOn: Binding(get: { model.saved.isSilent }, set: { model.setSilent($0) })) {
                Label(L.silentMode.t, systemImage: model.saved.isSilent ? "bell.slash.fill" : "bell.slash")
            }
            .help(L.silentModeHelp.t)
            .accessibilityIdentifier("toolbar-silent")

            PauseMenu(showsTitle: false)

            BlockAllButton(isConfirming: $isConfirmingUnblock)
        }
    }
}

/// The panic switch. Turning it on is instant; turning it off asks first.
struct BlockAllButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var isConfirming: Bool
    var isLarge = false

    var body: some View {
        let isOn = model.saved.isBlockAll
        Button {
            if isOn {
                isConfirming = true
            } else {
                withAnimation(.fw(reduceMotion)) { model.setBlockAll(true) }
            }
        } label: {
            Label(isOn ? L.blockAllOn.t : L.blockAll.t, systemImage: isOn ? "lock.fill" : "lock.open.fill")
                .symbolEffect(.bounce, value: isOn)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.fw(isOn ? .destructive : .secondary, compact: !isLarge))
        .help(L.blockAllHelp.t)
        .accessibilityIdentifier("block-all")
        .accessibilityValue(isOn ? L.on.t : L.off.t)
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.m) {
                ShieldMark(mode: shieldMode, isAnimated: false).frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "FilterWall").font(.system(.title3, design: .rounded, weight: .bold))
                    Text(statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(statusColor)
                        .contentTransition(.opacity)
                }
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.m)
            .accessibilityElement(children: .combine)

            ForEach(AppModel.Section.allCases) { section in
                SidebarItem(section: section, isSelected: model.section == section, badge: badge(for: section), namespace: selection) {
                    withAnimation(.fw(reduceMotion)) { model.section = section }
                }
            }
            Spacer(minLength: Theme.Space.l)
            LanguageSwitch()
            ProfileSwitcher()
        }
        .padding(Theme.Space.m)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var shieldMode: ShieldMark.Mode {
        switch model.protection {
        case .protected: .protected
        case .monitoring: .watching
        case .paused: .paused
        case .blockAll: .blockAll
        }
    }

    private var statusText: String {
        switch model.protection {
        case .protected: model.isDemo ? L.statusDemo.t : L.statusProtected.t
        case .monitoring: L.statusMonitoring.t
        case .paused: model.pauseRemaining.map { L.statusPausedFor.f(Format.clock($0)) } ?? L.statusPaused.t
        case .blockAll: L.statusBlockAll.t
        }
    }

    private var statusColor: Color {
        switch model.protection {
        case .protected: model.isDemo ? Theme.pending : Theme.allowed
        case .monitoring: Theme.signal
        case .paused: Theme.pending
        case .blockAll: Theme.blocked
        }
    }

    private func badge(for section: AppModel.Section) -> String? {
        switch section {
        case .connections: model.openFlowCount > 0 ? "\(model.openFlowCount)" : nil
        case .rules: model.rules.isEmpty ? nil : "\(model.rules.count)"
        default: nil
        }
    }
}

private struct SidebarItem: View {
    let section: AppModel.Section
    let isSelected: Bool
    let badge: String?
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: section.symbol)
                    .font(.body.weight(.semibold))
                    .frame(width: 22)
                    .foregroundStyle(isSelected ? Theme.brand : Theme.textSecondary)
                    .symbolEffect(.bounce, value: isSelected)
                Text(section.title)
                    .font(.system(.body, design: .rounded, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(Theme.text)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .contentTransition(.numericText())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.text.opacity(0.08)))
                }
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.Radius.small + 2, style: .continuous)
                        .fill(Theme.brand.opacity(0.16))
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if isHovering {
                    RoundedRectangle(cornerRadius: Theme.Radius.small + 2, style: .continuous).fill(Theme.text.opacity(0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityIdentifier("nav-" + section.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The active profile, with a menu to switch, add, rename or remove profiles.
struct ProfileSwitcher: View {
    @Environment(AppModel.self) private var model
    @State private var isAdding = false
    @State private var isRenaming = false
    @State private var name = ""

    var body: some View {
        let active = model.activeProfile
        Menu {
            ForEach(model.saved.profiles) { profile in
                Button {
                    model.selectProfile(profile.id)
                } label: {
                    Label(profile.displayName, systemImage: profile.id == active.id ? "checkmark" : profile.symbol)
                }
            }
            Divider()
            Button(L.profileAdd.t, systemImage: "plus") {
                name = ""
                isAdding = true
            }
            if active.builtin == nil {
                Button(L.profileRename.t, systemImage: "pencil") {
                    name = active.name
                    isRenaming = true
                }
                Button(L.profileDelete.t, systemImage: "trash", role: .destructive) { model.deleteProfile(active.id) }
            }
        } label: {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: active.symbol)
                    .foregroundStyle(Theme.brand)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.brand.opacity(0.14)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(L.profile.t).font(.caption).foregroundStyle(Theme.textSecondary)
                    Text(active.displayName).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.text)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding(Theme.Space.m)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fwCard(radius: Theme.Radius.medium)
        .accessibilityIdentifier("profile-switcher")
        .accessibilityLabel(L.profile.t)
        .accessibilityValue(active.displayName)
        .alert(L.profileAdd.t, isPresented: $isAdding) {
            TextField(L.profileName.t, text: $name)
            Button(L.add.t) { model.addProfile(named: name) }
            Button(L.cancel.t, role: .cancel) {}
        }
        .alert(L.profileRename.t, isPresented: $isRenaming) {
            TextField(L.profileName.t, text: $name)
            Button(L.save.t) { model.renameProfile(active.id, to: name) }
            Button(L.cancel.t, role: .cancel) {}
        }
    }
}
