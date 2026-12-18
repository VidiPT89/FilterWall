import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label(L.settingsGeneral.t, systemImage: "gearshape") }
            ProtectionSettings()
                .tabItem { Label(L.settingsProtection.t, systemImage: "shield.lefthalf.filled") }
            NotificationSettings()
                .tabItem { Label(L.settingsNotifications.t, systemImage: "bell.badge") }
            DataSettings()
                .tabItem { Label(L.settingsData.t, systemImage: "externaldrive") }
            DiagnosticsSettings()
                .tabItem { Label(L.settingsDiagnostics.t, systemImage: "stethoscope") }
            AboutSettings()
                .tabItem { Label(L.settingsAbout.t, systemImage: "info.circle") }
        }
        .frame(width: 600, height: 540)
        .tint(Theme.brand)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        @Bindable var preferences = model.preferences
        Form {
            Section {
                Picker(L.settingsLanguage.t, selection: Binding(get: { preferences.language }, set: { model.setLanguage($0) })) {
                    ForEach(Language.allCases, id: \.self) { Text(verbatim: $0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings-language")
                Picker(L.settingsAppearance.t, selection: Binding(get: { preferences.appearance }, set: { model.setAppearance($0) })) {
                    Text(L.appearanceDark.t).tag(AppearanceMode.dark)
                    Text(L.appearanceLight.t).tag(AppearanceMode.light)
                    Text(L.appearanceSystem.t).tag(AppearanceMode.system)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings-appearance")
            }
            Section {
                Toggle(L.settingsLaunchAtLogin.t, isOn: Binding(get: { launchAtLogin }, set: { wanted in
                    if LoginItem.setEnabled(wanted) {
                        launchAtLogin = wanted
                    } else {
                        model.notice = AppModel.Notice(text: L.settingsLaunchFailed.t, isError: true)
                    }
                }))
                Toggle(L.settingsKeepInMenuBar.t, isOn: $preferences.keepInMenuBar)
                Toggle(L.settingsShowDock.t, isOn: Binding(get: { preferences.showDockIcon }, set: { show in
                    preferences.showDockIcon = show
                    NSApp.setActivationPolicy(show ? .regular : .accessory)
                    if !show { NSApp.activate() }
                }))
            } footer: {
                Text(L.settingsMenuBarHelp.t).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Section {
                Button(L.menuSetupGuide.t) {
                    model.isSetupVisible = true
                    NSApp.windows.first { $0.identifier?.rawValue.contains(WindowID.main) == true }?.makeKeyAndOrderFront(nil)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ProtectionSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let manager = model.extensionManager
        Form {
            Section {
                LabeledContent(L.defaultAction.t) { DefaultActionPicker() }
                Toggle(L.silentMode.t, isOn: Binding(get: { model.saved.isSilent }, set: { model.setSilent($0) }))
                    .accessibilityIdentifier("settings-silent")
                Toggle(isOn: Binding(get: { model.isMonitoring }, set: { model.setMonitoring($0) })) {
                    Text(L.monitorMode.t)
                    Text(L.monitorModeHelp.t)
                }
                .accessibilityIdentifier("settings-monitor")
                LabeledContent(L.settingsAlertTimeout.t) {
                    Stepper(L.settingsSeconds.f(Int(model.saved.alertTimeout)),
                            value: Binding(get: { model.saved.alertTimeout }, set: { model.setAlertTimeout($0) }), in: 5...120, step: 5)
                }
            } footer: {
                Text(L.settingsDefaultHelp.f(model.activeProfile.displayName)).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Section(L.settingsFilter.t) {
                ExtensionStatusRow()
                if model.isDemo {
                    Label(L.demoExplanation.t, systemImage: "theatermasks.fill").font(.callout).foregroundStyle(Theme.pending)
                }
                switch manager.status {
                case .unavailable:
                    Text(L.setupUnavailable.t).font(.callout).foregroundStyle(Theme.textSecondary)
                case .wrongLocation:
                    Text(L.setupMoveText.t).font(.callout).foregroundStyle(Theme.textSecondary)
                    Button(L.setupMoveButton.t) {
                        if !manager.moveToApplications() { manager.revealForMoving() }
                    }
                case .needsApproval:
                    Text(L.setupApprovalPath.t).font(.callout)
                    HStack {
                        Button(L.setupOpenSettings.t) { manager.openSystemSettings() }
                        Button(L.settingsRefresh.t) { manager.refresh(force: true) }
                    }
                case .filterDisabled:
                    Button(L.setupAllowFilter.t) { manager.enableFilter() }.disabled(manager.isBusy)
                case .active:
                    HStack {
                        Button(L.settingsRepair.t) { manager.activate() }.disabled(manager.isBusy)
                        Button(L.settingsTurnOffFilter.t) { manager.disableFilter() }.disabled(manager.isBusy)
                    }
                case .notInstalled, .failed, .activating:
                    HStack {
                        Button(L.setupActivate.t) { manager.activate() }.disabled(manager.isBusy)
                        Button(L.settingsRefresh.t) { manager.refresh(force: true) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct NotificationSettings: View {
    @Environment(AppModel.self) private var model
    @State private var notifier = BlockNotifier()

    var body: some View {
        @Bindable var preferences = model.preferences
        Form {
            Section {
                Toggle(L.settingsNotifyBlocks.t, isOn: Binding(get: { preferences.notifyBlocks }, set: { wanted in
                    guard wanted else {
                        preferences.notifyBlocks = false
                        return
                    }
                    Task {
                        if await notifier.requestPermission() {
                            preferences.notifyBlocks = true
                        } else {
                            model.notice = AppModel.Notice(text: L.settingsNotifyDenied.t, isError: true)
                        }
                    }
                }))
            } footer: {
                Text(L.settingsNotifyHelp.t).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct DataSettings: View {
    @Environment(AppModel.self) private var model
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var document: JSONDocument?
    @State private var isConfirmingClear = false
    @State private var isConfirmingReset = false

    var body: some View {
        @Bindable var preferences = model.preferences
        Form {
            Section(L.settingsLogLimits.t) {
                Picker(L.settingsKeepFor.t, selection: $preferences.logMaxDays) {
                    ForEach([1, 7, 30, 90], id: \.self) { Text(L.settingsDays.f($0)).tag($0) }
                }
                Picker(L.settingsKeepUpTo.t, selection: $preferences.logMaxEntries) {
                    ForEach([10000, 50000, 100_000], id: \.self) { Text(L.settingsEntries.f(Format.count($0))).tag($0) }
                }
            }
            .onChange(of: preferences.logMaxDays) { model.applyLogLimits() }
            .onChange(of: preferences.logMaxEntries) { model.applyLogLimits() }
            Section(L.settingsRulesData.t) {
                HStack {
                    Button(L.settingsExportRules.t) {
                        guard let data = try? model.exportRulesData() else { return }
                        document = JSONDocument(data: data)
                        isExporting = true
                    }
                    Button(L.settingsImportRules.t) { isImporting = true }
                }
            }
            Section {
                HStack {
                    Button(L.settingsClearLog.t) { isConfirmingClear = true }
                    Button(L.settingsReset.t, role: .destructive) { isConfirmingReset = true }
                }
            } footer: {
                Text(L.settingsDataHelp.t).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .formStyle(.grouped)
        .fileExporter(isPresented: $isExporting, document: document, contentType: .json, defaultFilename: "FilterWall-rules") { result in
            if case .success = result { model.notice = AppModel.Notice(text: L.exportDone.t) }
            document = nil
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                model.notice = AppModel.Notice(text: L.importFailed.t, isError: true)
                return
            }
            model.importRules(from: data)
        }
        .confirmationDialog(L.settingsClearLogConfirm.t, isPresented: $isConfirmingClear) {
            Button(L.settingsClearLog.t, role: .destructive) { model.clearLog() }
            Button(L.cancel.t, role: .cancel) {}
        }
        .confirmationDialog(L.settingsResetConfirm.t, isPresented: $isConfirmingReset) {
            Button(L.settingsReset.t, role: .destructive) { model.resetEverything() }
            Button(L.cancel.t, role: .cancel) {}
        }
    }
}

/// Where the filter stands, for when something does not behave: states and counts, never traffic.
private struct DiagnosticsSettings: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingRemoval = false

    var body: some View {
        let manager = model.extensionManager
        let status = model.filterStatus
        Form {
            Section {
                LabeledContent(L.diagMode.t, value: model.isDemo ? L.diagModeDemo.t : L.diagModeLive.t)
                LabeledContent(L.diagExtension.t, value: ExtensionStatusRow.text(manager.status))
                LabeledContent(L.diagSync.t) {
                    HStack(spacing: Theme.Space.s) {
                        Text(syncText).foregroundStyle(model.sync == .failed ? Theme.blocked : Theme.textSecondary)
                        if model.sync == .failed {
                            Button(L.diagRetry.t) { model.resendToFilter() }.controlSize(.small)
                        }
                    }
                }
                .accessibilityIdentifier("diag-sync")
            }
            Section(L.diagFilter.t) {
                if let status {
                    LabeledContent(L.diagRunningSince.t, value: Format.dateTime(status.startedAt))
                    LabeledContent(L.diagRulesLoaded.t, value: Format.count(status.rules))
                    LabeledContent(L.diagBlocklistHosts.t, value: Format.count(status.blocklistHosts))
                    LabeledContent(L.diagHandled.t, value: Format.count(status.handled))
                    LabeledContent(L.diagOpen.t, value: Format.count(status.open))
                    LabeledContent(L.diagWaiting.t, value: Format.count(status.waiting))
                } else {
                    Text(model.isCheckingFilter ? L.syncApplying.t : L.diagNoAnswer.t)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .accessibilityIdentifier("diag-filter")
            Section {
                HStack {
                    Button(L.settingsRefresh.t) {
                        manager.refresh(force: true)
                        model.refreshFilterStatus()
                    }
                    .disabled(model.isCheckingFilter)
                    .accessibilityIdentifier("diag-refresh")
                    Button(L.diagCopy.t) {
                        let report = model.diagnosticsReport(extensionStatus: Self.plain(manager.status))
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report, forType: .string)
                        model.notice = AppModel.Notice(text: L.diagCopied.t)
                    }
                    .accessibilityIdentifier("diag-copy")
                    Spacer()
                    if manager.status != .unavailable, manager.status != .notInstalled, manager.status != .wrongLocation {
                        Button(L.diagUninstall.t, role: .destructive) { isConfirmingRemoval = true }
                            .disabled(manager.isBusy)
                            .accessibilityIdentifier("diag-uninstall")
                    }
                }
            } footer: {
                Text(L.diagHelp.t).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshFilterStatus() }
        .confirmationDialog(L.diagUninstallConfirm.t, isPresented: $isConfirmingRemoval) {
            Button(L.diagUninstallButton.t, role: .destructive) { manager.uninstall() }
            Button(L.cancel.t, role: .cancel) {}
        } message: {
            Text(L.diagUninstallMessage.t)
        }
    }

    private var syncText: String {
        switch model.sync {
        case .idle: L.syncIdle.t
        case .applying: L.syncApplying.t
        case .applied(let date): L.syncApplied.f(Format.time(date))
        case .failed: L.syncFailed.t
        }
    }

    /// The state in fixed English words, for a report that reads the same in either language.
    private static func plain(_ status: ExtensionManager.Status) -> String {
        switch status {
        case .unavailable: "unavailable (build not signed for the filter)"
        case .wrongLocation: "app is not in /Applications"
        case .notInstalled: "not installed"
        case .activating: "activating"
        case .needsApproval: "waiting for approval"
        case .filterDisabled: "installed, filter off"
        case .active: "active"
        case .failed(let message): "failed: " + message
        }
    }
}

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text(verbatim: "FilterWall").font(.system(size: 28, weight: .bold, design: .rounded))
            Text(L.aboutVersion.f(Self.version, Self.build)).font(.callout).foregroundStyle(Theme.textSecondary)
            Text(L.introTagline.t).foregroundStyle(Theme.textSecondary)
            Text(verbatim: Links.developer)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .padding(.top, Theme.Space.s)
                .accessibilityIdentifier("about-developer")
            HStack(spacing: Theme.Space.l) {
                Link(L.aboutWebsite.t, destination: Links.website)
                Link(L.aboutGitHub.t, destination: Links.github)
                Link(L.aboutPrivacy.t, destination: Links.privacy)
            }
            .tint(Theme.signal)
            Text(L.aboutPrivacyLine.t)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.Space.xxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.Space.xl)
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    private static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
