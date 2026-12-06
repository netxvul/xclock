import AppKit

/// Reference-counted activation policy helper for menu-bar-only (.accessory) apps.
/// Switches to .regular while Settings is open so macOS gives it proper focus & glass chrome,
/// then returns to .accessory when closed.
@MainActor
enum AppActivationPolicy {
    private static var count = 0

    static func enter() {
        count += 1
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func leave() {
        count = max(0, count - 1)
        guard count == 0 else { return }
        Task { @MainActor in
            // Settings may have opened again before this ran.
            guard count == 0 else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
