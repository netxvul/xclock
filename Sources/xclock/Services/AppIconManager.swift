import AppKit

/// Shows the app icon the user picked in Settings > General.
///
/// The bundle ships with the default icon (`AppIcon.icns`, 灵感时钟). Another choice is applied in two places:
/// - the running app (Dock while Settings is open, ⌘-Tab, alerts), through `NSApp.applicationIconImage`;
/// - Finder and Launchpad, as a custom icon on the app bundle. Going back to the default removes that custom icon,
///   so the bundle is left as it was shipped.
@MainActor
enum AppIconManager {
    private static var cache: [AppIconStyle: NSImage] = [:]

    /// The icon for a style, from the app's resources (or the SwiftPM bundle under `swift run`).
    static func image(for style: AppIconStyle) -> NSImage? {
        if let cached = cache[style] { return cached }
        let url = Bundle.main.url(forResource: style.resourceName, withExtension: "icns")
            ?? Bundle.module.url(forResource: style.resourceName, withExtension: "icns", subdirectory: "AppIcons")
        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        cache[style] = image
        return image
    }

    /// Called when the user changes the icon: updates the running app and Finder.
    static func apply(_ style: AppIconStyle) {
        updateRunningIcon(style)
        updateFinderIcon(style)
    }

    /// Called at launch. The Finder icon is only written for a non-default choice, which also puts it back
    /// after an update has replaced the app bundle.
    static func applyAtLaunch(_ style: AppIconStyle) {
        updateRunningIcon(style)
        if style != .idea {
            updateFinderIcon(style)
        }
    }

    private static func updateRunningIcon(_ style: AppIconStyle) {
        // nil restores the bundle's own icon.
        NSApp.applicationIconImage = style == .idea ? nil : image(for: style)
    }

    private static func updateFinderIcon(_ style: AppIconStyle) {
        let path = Bundle.main.bundlePath
        // Only for the packaged .app, and only where this user may write it (not a root-owned copy).
        guard path.hasSuffix(".app"), FileManager.default.isWritableFile(atPath: path) else { return }
        let icon = style == .idea ? nil : image(for: style)
        if NSWorkspace.shared.setIcon(icon, forFile: path, options: []) {
            NSWorkspace.shared.noteFileSystemChanged(path)
        }
    }
}
