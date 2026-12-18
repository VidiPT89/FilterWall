import SwiftUI

/// The single model shared by the window, the menu bar and the app delegate.
@MainActor
enum Runtime {
    static let model = AppModel(preferences: LaunchOptions.isUITesting ? .forUITesting() : Preferences(defaults: .standard))
}

@main
struct FilterWallApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = Runtime.model

    var body: some Scene {
        Window("FilterWall", id: WindowID.main) {
            RootView()
                .environment(model)
                .environment(\.locale, Localizer.shared.locale)
        }
        .defaultSize(width: 1220, height: 780)
        .windowToolbarStyle(.unified)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
                .environment(\.locale, Localizer.shared.locale)
        }

        MenuBarExtra {
            MenuBarPanel()
                .environment(model)
                .environment(\.locale, Localizer.shared.locale)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

enum WindowID {
    static let main = "main"
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var alertPanel: AlertPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = Runtime.model
        AppearanceApplier.apply(model.preferences.appearance, animated: false)
        NSApp.setActivationPolicy(model.preferences.showDockIcon ? .regular : .accessory)
        if !LaunchOptions.isUITesting, !LaunchOptions.isUnitTesting {
            let panel = AlertPanelController(model: model)
            model.onAlertsChanged = { [weak panel] in panel?.sync() }
            alertPanel = panel
        }
        model.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !Runtime.model.preferences.keepInMenuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        Runtime.model.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        true
    }
}

/// Menus and keyboard shortcuts.
struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(L.menuNewRule.t) {
                openWindow(id: WindowID.main)
                model.section = .rules
                model.newRuleDraft()
            }
            .keyboardShortcut("n")
        }
        CommandGroup(after: .textEditing) {
            Button(L.menuFind.t) { model.searchRequest += 1 }
                .keyboardShortcut("f")
        }
        CommandGroup(after: .sidebar) {
            ForEach(Array(AppModel.Section.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) {
                    openWindow(id: WindowID.main)
                    model.section = section
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Divider()
        }
        CommandMenu(L.menuProtection.t) {
            Toggle(L.blockAll.t, isOn: Binding(get: { model.saved.isBlockAll }, set: { model.setBlockAll($0) }))
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Toggle(L.silentMode.t, isOn: Binding(get: { model.saved.isSilent }, set: { model.setSilent($0) }))
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Toggle(L.monitorMode.t, isOn: Binding(get: { model.isMonitoring }, set: { model.setMonitoring($0) }))
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Toggle(L.pauseProtection.t, isOn: Binding(get: { model.saved.isPaused }, set: { model.setPaused($0) }))
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Menu(L.pauseProtection.t) {
                Button(L.pause5.t) { model.pause(for: .minutes5) }
                Button(L.pause15.t) { model.pause(for: .minutes15) }
                Button(L.pause60.t) { model.pause(for: .hour) }
            }
            Divider()
            Button(L.menuAllowPending.t) { model.answerOldestAlert(.allow) }
                .keyboardShortcut("a", modifiers: [.command, .option])
                .disabled(model.alerts.isEmpty)
            Button(L.menuBlockPending.t) { model.answerOldestAlert(.block) }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(model.alerts.isEmpty)
            Divider()
            Menu(L.profile.t) {
                ForEach(model.saved.profiles) { profile in
                    Toggle(profile.displayName, isOn: Binding(get: { model.activeProfile.id == profile.id },
                                                              set: { _ in model.selectProfile(profile.id) }))
                }
            }
        }
        CommandGroup(replacing: .help) {
            Button(L.menuSetupGuide.t) {
                openWindow(id: WindowID.main)
                model.isSetupVisible = true
            }
            Link(L.aboutWebsite.t, destination: Links.website)
            Link(L.aboutGitHub.t, destination: Links.repository)
        }
    }
}

enum Links {
    static let website = URL(string: "https://ividi.dev/")!
    static let github = URL(string: "https://github.com/VidiPT89/")!
    static let repository = URL(string: "https://github.com/VidiPT89/FilterWall")!
    static let privacy = URL(string: "https://github.com/VidiPT89/FilterWall/blob/main/PRIVACY.md")!
    static let developer = "Developed by David Arsénio Martins"
}

extension AppModel.Section {
    @MainActor var title: String {
        switch self {
        case .dashboard: L.navDashboard.t
        case .connections: L.navConnections.t
        case .apps: L.navApps.t
        case .rules: L.navRules.t
        case .log: L.navLog.t
        case .blocklists: L.navBlocklists.t
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .connections: "point.3.connected.trianglepath.dotted"
        case .apps: "square.grid.2x2.fill"
        case .rules: "checklist"
        case .log: "clock.arrow.circlepath"
        case .blocklists: "hand.raised.fill"
        }
    }
}
