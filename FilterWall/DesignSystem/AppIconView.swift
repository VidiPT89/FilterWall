import AppKit
import SwiftUI

/// Icons for real apps, read once from disk and kept.
@MainActor
enum AppIconCache {
    private static var images: [String: NSImage] = [:]

    static func icon(forPath path: String) -> NSImage? {
        let bundlePath = enclosingBundle(of: path)
        if let cached = images[bundlePath] { return cached }
        guard FileManager.default.fileExists(atPath: bundlePath) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: bundlePath)
        images[bundlePath] = image
        return image
    }

    /// The outermost .app that contains the executable, or the path itself.
    static func enclosingBundle(of path: String) -> String {
        var url = URL(fileURLWithPath: path)
        var outermost: URL?
        while url.path != "/" {
            if url.pathExtension == "app" { outermost = url }
            url.deleteLastPathComponent()
        }
        return outermost?.path ?? path
    }
}

/// The icon of the program behind a connection. Simulated apps get a drawn tile.
struct AppIconView: View {
    let app: AppIdentity
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let style = DemoCatalog.style(for: app) {
                tile(symbol: style.symbol, color: style.color)
            } else if let path = app.path, let image = AppIconCache.icon(forPath: path) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                tile(symbol: app.isSigned ? "app.dashed" : "terminal.fill", color: Theme.inactive)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func tile(symbol: String, color: Color) -> some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(LinearGradient(colors: [color, color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(size * 0.04)
    }
}
