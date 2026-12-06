//
//  SettingsWindowController.swift
//  xclock
//
//  A singleton NSWindowController that creates the settings window with
//  .fullSizeContentView for liquid glass rendering on macOS 26.
//  Built from the settings-ui skill's reference implementation.
//
//  Usage:
//    SettingsWindowController.show(tab: .general)
//

import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private static var shared: SettingsWindowController?

    /// Whether this window currently holds the app in `.regular` activation policy.
    private var holdsActivationPolicy = false

    /// Show the settings window, optionally jumping to a specific tab.
    static func show(tab: SettingsTab? = nil) {
        if let tab {
            SettingsNavigation.shared.selectedTab = tab
        }

        if shared == nil {
            shared = SettingsWindowController()
        }

        shared?.showWindow(nil)
    }

    /// The window's one width; only the height changes, as in System Settings and Kex.
    static let width: CGFloat = 860
    private static let height: CGFloat = 680
    private static let frameName = "SettingsWindow.v2"

    private init() {
        let window = SettingsWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: Self.width, height: Self.height)),
            styleMask: [
                .titled,
                .closable,
                .resizable,
                .miniaturizable,
                .fullSizeContentView, // Required for liquid glass rounded corners
            ],
            backing: .buffered,
            defer: false
        )

        super.init(window: window)
        configureWindow()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureWindow() {
        guard let window else { return }

        window.title = L10n(settings: .shared).settingsTitle
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .automatic
        window.isMovableByWindowBackground = true
        window.tabbingMode = .disallowed
        // Made key, the window comes to the Space in front: xclock is an accessory app.
        window.collectionBehavior.insert(.moveToActiveSpace)
        // A window of one width has no full screen: the green button only makes it taller.
        window.collectionBehavior.insert(.fullScreenNone)
        window.delegate = self

        // The content first, without letting it size the window, then the frame it had last time.
        let hosting = NSHostingController(rootView: SettingsView())
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(CGSize(width: Self.width, height: Self.height))
        window.minSize = NSSize(width: Self.width, height: 460)
        window.maxSize = NSSize(width: Self.width, height: .greatestFiniteMagnitude)
        if !window.setFrameUsingName(Self.frameName) { window.center() }
        if window.frame.width != Self.width { window.setFrame(SettingsWindow.held(window.frame), display: false) }
        window.setFrameAutosaveName(Self.frameName)
    }

    override func showWindow(_ sender: Any?) {
        // Opened from another Space: bring the window here instead of switching Spaces.
        if let window, window.isVisible, !window.isOnActiveSpace,
           window.attachedSheet == nil, !window.styleMask.contains(.fullScreen) {
            window.orderOut(nil)
        }

        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)

        // xclock is menu-bar-only (.accessory): switch to .regular while Settings is open.
        if holdsActivationPolicy {
            NSApp.activate(ignoringOtherApps: true)
        } else {
            holdsActivationPolicy = true
            AppActivationPolicy.enter()
        }

        // Don't start with a text field (such as the ICS URL) focused.
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeFirstResponder(nil)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if holdsActivationPolicy {
            holdsActivationPolicy = false
            AppActivationPolicy.leave()
        }
        Self.shared = nil
    }
}

/// The settings window, held at `SettingsWindowController.width` whoever sets its frame:
/// `minSize` and `maxSize` bound only a resize by the pointer, not one from a window manager.
final class SettingsWindow: NSWindow {
    @MainActor static func held(_ frame: NSRect) -> NSRect {
        let width = SettingsWindowController.width
        guard frame.width != width else { return frame }
        return NSRect(x: (frame.midX - width / 2).rounded(), y: frame.minY, width: width, height: frame.height)
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(styleMask.contains(.fullScreen) ? frameRect : Self.held(frameRect), display: flag)
    }

    override func setFrame(_ frameRect: NSRect, display displayFlag: Bool, animate animateFlag: Bool) {
        super.setFrame(styleMask.contains(.fullScreen) ? frameRect : Self.held(frameRect), display: displayFlag, animate: animateFlag)
    }
}
