import AppKit
@preconcurrency import NetworkExtension
import Observation
import SystemExtensions

/// Installs the system extension and switches the network filter on, tracking every state on the way.
@MainActor
@Observable
final class ExtensionManager: NSObject {
    enum Status: Equatable {
        /// This build is not signed with the entitlements the filter needs.
        case unavailable
        /// The app is not in /Applications, where macOS requires it to be.
        case wrongLocation
        case notInstalled
        case activating
        case needsApproval
        /// Installed, but the filter is off: never allowed, or switched off in System Settings.
        case filterDisabled
        case active
        case failed(String)
    }

    private(set) var status: Status = .notInstalled
    private(set) var isBusy = false
    @ObservationIgnored var onStatusChange: ((Status) -> Void)?
    @ObservationIgnored private var observer: NSObjectProtocol?
    /// True while the request in flight removes the extension, not installs it.
    @ObservationIgnored private var isRemoving = false

    var isActive: Bool { status == .active }

    /// True when the build carries a team identifier, so the entitlements can be honoured.
    static var isSigned: Bool {
        let group = Bundle.main.object(forInfoDictionaryKey: Identifiers.appGroupKey) as? String ?? ""
        return !group.isEmpty && group != Identifiers.appBundleID
    }

    static var isInApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    func start() {
        guard !LaunchOptions.isUITesting, !LaunchOptions.isUnitTesting, Self.isSigned else {
            set(.unavailable)
            return
        }
        observer = NotificationCenter.default.addObserver(forName: .NEFilterConfigurationDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    private func set(_ new: Status) {
        guard status != new else { return }
        status = new
        onStatusChange?(new)
    }

    /// Reads the filter configuration to learn whether the filter is on.
    /// While a request is in flight the answer would be premature, unless the user asks for it (`force`).
    func refresh(force: Bool = false) {
        guard Self.isSigned, !isRemoving else { return }
        guard force || (status != .activating && status != .needsApproval) else { return }
        if force { isBusy = false }
        Task {
            do {
                try await NEFilterManager.shared().loadFromPreferences()
            } catch {
                set(.failed(error.localizedDescription))
                return
            }
            let manager = NEFilterManager.shared()
            if manager.providerConfiguration == nil {
                set(Self.isInApplications ? .notInstalled : .wrongLocation)
            } else {
                set(manager.isEnabled ? .active : .filterDisabled)
            }
        }
    }

    /// Asks macOS to install or update the extension. The user approves it in System Settings.
    func activate() {
        guard Self.isSigned else { return set(.unavailable) }
        guard Self.isInApplications else { return set(.wrongLocation) }
        isBusy = true
        set(.activating)
        let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: Identifiers.extensionBundleID, queue: .main)
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    /// Saves a filter configuration that is switched on. macOS asks the user to allow it the first time.
    func enableFilter() {
        guard Self.isSigned else { return set(.unavailable) }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                let manager = NEFilterManager.shared()
                try await manager.loadFromPreferences()
                let configuration = manager.providerConfiguration ?? NEFilterProviderConfiguration()
                configuration.filterSockets = true
                configuration.filterPackets = false
                manager.providerConfiguration = configuration
                manager.localizedDescription = "FilterWall"
                manager.isEnabled = true
                try await manager.saveToPreferences()
                set(.active)
            } catch {
                set(.failed(error.localizedDescription))
            }
        }
    }

    func disableFilter() {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                let manager = NEFilterManager.shared()
                try await manager.loadFromPreferences()
                manager.isEnabled = false
                try await manager.saveToPreferences()
                set(.filterDisabled)
            } catch {
                set(.failed(error.localizedDescription))
            }
        }
    }

    /// Removes the filter configuration and asks macOS to uninstall the extension.
    func uninstall() {
        guard Self.isSigned else { return set(.unavailable) }
        isBusy = true
        isRemoving = true
        Task {
            let manager = NEFilterManager.shared()
            try? await manager.loadFromPreferences()
            try? await manager.removeFromPreferences()
            let request = OSSystemExtensionRequest.deactivationRequest(forExtensionWithIdentifier: Identifiers.extensionBundleID, queue: .main)
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
        }
    }

    /// Opens the pane where the extension is approved.
    func openSystemSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension?ExtensionItems",
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) { return }
        }
    }

    /// Shows the app in Finder so it can be dragged to Applications.
    func revealForMoving() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    /// Copies the app to /Applications and reopens it from there.
    func moveToApplications() -> Bool {
        let destination = URL(fileURLWithPath: "/Applications").appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.trashItem(at: destination, resultingItemURL: nil)
            }
            try FileManager.default.copyItem(at: Bundle.main.bundleURL, to: destination)
        } catch {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: destination, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
        return true
    }
}

extension ExtensionManager: OSSystemExtensionRequestDelegate {
    nonisolated func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                             withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        .replace
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        MainActor.assumeIsolated {
            isBusy = false
            set(.needsApproval)
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        MainActor.assumeIsolated {
            isBusy = false
            if isRemoving {
                isRemoving = false
                set(.notInstalled)
                return
            }
            guard result == .completed else {
                // The extension is replaced after the next restart.
                set(.needsApproval)
                return
            }
            set(.filterDisabled)
            enableFilter()
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        let message = error.localizedDescription
        MainActor.assumeIsolated {
            isBusy = false
            isRemoving = false
            set(.failed(message))
        }
    }
}
