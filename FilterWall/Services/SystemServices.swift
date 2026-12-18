import AppKit
import ServiceManagement
import UserNotifications

/// Opens the app when the user logs in.
@MainActor
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Returns false when macOS refused the change.
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}

/// System notifications for blocked connections, gathered so a burst becomes one notification per app.
@MainActor
final class BlockNotifier {
    private var waiting: [String: (name: String, hosts: [String])] = [:]
    private var flushTask: Task<Void, Never>?

    /// Asks for permission. Returns whether notifications may be shown.
    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
    }

    func blocked(_ flow: Flow) {
        var item = waiting[flow.app.key] ?? (flow.app.name, [])
        item.hosts.append(flow.displayHost)
        waiting[flow.app.key] = item
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            self?.flush()
        }
    }

    private func flush() {
        flushTask = nil
        for (key, item) in waiting {
            let content = UNMutableNotificationContent()
            content.title = L.notifyBlockedTitle.f(item.name)
            let unique = Array(Set(item.hosts)).sorted()
            content.body = item.hosts.count == 1
                ? L.notifyBlockedOne.f(unique[0])
                : L.notifyBlockedMany.f(item.hosts.count, unique.prefix(3).joined(separator: ", "))
            content.threadIdentifier = key
            let request = UNNotificationRequest(identifier: "blocked-" + key, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
        waiting.removeAll()
    }
}

/// Applies Dark, Light or System to every window, with a short cross-fade.
@MainActor
enum AppearanceApplier {
    static func apply(_ mode: AppearanceMode, animated: Bool) {
        let appearance: NSAppearance? = switch mode {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for window in NSApp.windows where window.isVisible {
                guard let layer = window.contentView?.superview?.layer else { continue }
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.35
                layer.add(fade, forKey: "appearance")
            }
        }
        NSApp.appearance = appearance
    }
}
