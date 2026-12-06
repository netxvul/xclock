import AppKit
import SwiftUI

/// Interactive Liquid Glass floating panel inspired by Dinky's `GlassPanel` / `GlassWindow`:
/// - On macOS 27+: uses the window's own native Liquid Glass (`NSWindow.StyleMask` bit 36 + `_glassWindowBackingGlassView`)
///   with hidden titlebar chrome and continuous rounded corners.
/// - On macOS 26: falls back seamlessly to public `NSGlassEffectView(style: .regular)`.
/// - On macOS 15: falls back to `NSVisualEffectView(.hudWindow)` with rounded corners.
///
/// Unlike a click-through HUD, this panel accepts mouse & keyboard input (for calendar clicks,
/// reminder checkboxes and buttons) and anchors cleanly beneath the status bar item
/// without an NSPopover arrow.
@MainActor
final class DropdownGlassPanel {
    let panel: NSPanel
    private let hostContainer: NSView
    private var hostingController: NSHostingController<AnyView>?
    private let requestsWindowGlass: Bool
    private var usesFallbackSurface = false
    private let cornerRadius: CGFloat

    /// Set from the start of a hide animation until it orders the panel out. A show in that window cancels it.
    private var isHiding = false
    private var hideGeneration = 0

    /// On screen and not on its way out.
    var isVisible: Bool { panel.isVisible && !isHiding }

    init(cornerRadius: CGFloat = 18) {
        self.cornerRadius = cornerRadius
        self.hostContainer = ZeroSafeAreaContainerView(frame: NSRect(x: 0, y: 0, width: 340, height: 300))
        self.hostContainer.autoresizingMask = [.width, .height]

        let windowGlass = ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
        )
        self.requestsWindowGlass = windowGlass

        var mask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        if windowGlass {
            mask.formUnion([.titled, .fullSizeContentView, DropdownGlassWindow.windowGlassStyle])
        }

        let panel = DropdownGlassWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 300),
            styleMask: mask,
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none

        self.panel = panel

        if windowGlass {
            panel.contentView = hostContainer
        } else {
            installFallbackSurface()
        }
        hideTitlebar()
    }

    func setRootView(_ view: AnyView) {
        let edgeToEdgeView = AnyView(view.ignoresSafeArea())
        if let existing = hostingController {
            existing.rootView = edgeToEdgeView
        } else {
            let hosting = NSHostingController(rootView: edgeToEdgeView)
            hosting.safeAreaRegions = []
            hosting.sizingOptions = .preferredContentSize
            hosting.view.frame = hostContainer.bounds
            hosting.view.autoresizingMask = [.width, .height]
            hostContainer.addSubview(hosting.view)
            hostingController = hosting
        }
    }

    func show(anchoredTo statusButton: NSStatusBarButton) {
        let targetSize = measuredContentSize()
        let targetFrame = computeAnchoredFrame(for: targetSize, relativeTo: statusButton)

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let wasVisible = panel.isVisible
        // A show during the hide animation cancels it: the hide's completion sees a newer generation and
        // leaves the panel on screen, and the fade is turned back below.
        if isHiding {
            isHiding = false
            hideGeneration += 1
        }

        if !wasVisible {
            let startFrame = reduceMotion
                ? targetFrame
                : targetFrame.offsetBy(dx: 0, dy: 6)
            panel.setFrame(startFrame, display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            dressGlass()
            DispatchQueue.main.async { [weak self] in
                self?.dressGlass()
            }

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = reduceMotion ? 0.14 : 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().alphaValue = 1
                if !reduceMotion {
                    panel.animator().setFrame(targetFrame, display: true)
                }
            }
        } else {
            // Smoothly resize when switching between Calendar and World Clock panels.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = reduceMotion ? 0.12 : 0.20
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(targetFrame, display: true)
            }
            dressGlass()
        }

        // Like Kex's menu bar menu and HUD panels: never activate xclock. A `.nonactivatingPanel` can take
        // key status (for Esc and hover) while the app you were in stays the active one, keeping its menu
        // bar, its key window's appearance and, once the panel closes, the keyboard.
        panel.makeKey()
    }

    func updateSizeIfVisible(anchoredTo statusButton: NSStatusBarButton?) {
        guard panel.isVisible, let statusButton else { return }
        let targetSize = measuredContentSize()
        guard abs(targetSize.width - panel.frame.width) > 1 || abs(targetSize.height - panel.frame.height) > 1 else {
            return
        }
        let targetFrame = computeAnchoredFrame(for: targetSize, relativeTo: statusButton)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.08 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().setFrame(targetFrame, display: true)
        }
    }

    func hide(completion: (() -> Void)? = nil) {
        guard panel.isVisible, !isHiding else {
            completion?()
            return
        }
        isHiding = true
        hideGeneration += 1
        let generation = hideGeneration
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let endFrame = reduceMotion ? panel.frame : panel.frame.offsetBy(dx: 0, dy: 4)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.10 : 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0
            if !reduceMotion {
                panel.animator().setFrame(endFrame, display: true)
            }
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.isHiding, self.hideGeneration == generation else { return }
                self.isHiding = false
                self.panel.resignKey()
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
                completion?()
            }
        }
    }

    // MARK: - Sizing & Positioning

    private func measuredContentSize() -> NSSize {
        guard let view = hostingController?.view else {
            return NSSize(width: 360, height: 420)
        }
        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize
        let width = max(320, ceil(fitting.width))
        let height = max(220, ceil(fitting.height))
        return NSSize(width: width, height: height)
    }

    private func computeAnchoredFrame(for size: NSSize, relativeTo button: NSStatusBarButton) -> NSRect {
        guard let buttonWindow = button.window else {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            return NSRect(
                x: screen.maxX - size.width - 12,
                y: screen.maxY - size.height - 8,
                width: size.width,
                height: size.height
            )
        }

        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenRect = buttonWindow.convertToScreen(buttonRectInWindow)
        let screen = buttonWindow.screen ?? NSScreen.screens.first { $0.frame.contains(buttonScreenRect.origin) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let margin: CGFloat = 10
        let topGap: CGFloat = 4

        // Center beneath the clicked menu bar button, clamped cleanly inside visible screen bounds.
        var x = round(buttonScreenRect.midX - size.width / 2.0)
        let maxX = visible.maxX - size.width - margin
        let minX = visible.minX + margin
        x = max(minX, min(x, maxX))

        let anchorBottom = min(visible.maxY, buttonScreenRect.minY)
        let y = max(visible.minY + margin, round(anchorBottom - topGap - size.height))
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    // MARK: - Dinky-style Liquid Glass Window Dressing

    private func dressGlass() {
        hideTitlebar()
        guard requestsWindowGlass, !usesFallbackSurface else {
            setFallbackCornerRadius()
            return
        }
        let selector = NSSelectorFromString("_glassWindowBackingGlassView")
        guard #available(macOS 26.0, *),
              panel.responds(to: selector),
              let glass = panel.perform(selector)?.takeUnretainedValue() as? NSGlassEffectView else {
            installFallbackSurface()
            setFallbackCornerRadius()
            return
        }
        glass.cornerRadius = cornerRadius
        glass.tintColor = nil
        if #available(macOS 27.0, *) {
            // Keep `effectIsInteractive = true` so macOS 27 renders full vibrant window Liquid Glass
            // refraction & specular edge highlights, while detaching the flex-press gesture target so
            // clicking inside the interactive dropdown panel does NOT squish/scale the entire window.
            glass.effectIsInteractive = true
            let sourcesSel = NSSelectorFromString("set_flexInteractionSources:")
            if glass.responds(to: sourcesSel) {
                glass.setValue(0, forKey: "_flexInteractionSources")
            }
            let targetSel = NSSelectorFromString("set_flexInteractionGestureTargetView:")
            if glass.responds(to: targetSel) {
                glass.setValue(nil, forKey: "_flexInteractionGestureTargetView")
            }
        }
        let activeSel = NSSelectorFromString("_setHasActiveAppearance:")
        if panel.responds(to: activeSel) {
            let setter = unsafeBitCast(panel.method(for: activeSel), to: (@convention(c) (NSObject, Selector, Bool) -> Void).self)
            setter(panel, activeSel, true)
        }
        let acquire = NSSelectorFromString("acquireKeyAppearance")
        if panel.responds(to: acquire) {
            panel.perform(acquire)
        }
        let refresh = NSSelectorFromString("_windowChangedKeyState")
        for object in [glass as NSObject, panel as NSObject] where object.responds(to: refresh) {
            object.perform(refresh)
        }
    }

    private func hideTitlebar() {
        if requestsWindowGlass {
            panel.standardWindowButton(.closeButton)?.superview?.superview?.isHidden = true
        }
        for buttonType in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(buttonType)?.isHidden = true
        }
    }

    private func installFallbackSurface() {
        guard !usesFallbackSurface else { return }
        let frame = panel.frame
        if requestsWindowGlass {
            panel.styleMask = [.borderless, .nonactivatingPanel]
        }
        hostContainer.removeFromSuperview()

        let surface: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.tintColor = nil
            glass.cornerRadius = cornerRadius
            glass.contentView = hostContainer
            surface = glass
        } else {
            let material = NSVisualEffectView()
            material.blendingMode = .behindWindow
            material.material = .hudWindow
            material.state = .active
            material.wantsLayer = true
            material.layer?.cornerRadius = cornerRadius
            material.layer?.masksToBounds = true
            hostContainer.frame = material.bounds
            hostContainer.autoresizingMask = [.width, .height]
            material.addSubview(hostContainer)
            surface = material
        }
        surface.autoresizingMask = [.width, .height]
        panel.contentView = surface
        panel.setFrame(frame, display: false)
        usesFallbackSurface = true
    }

    private func setFallbackCornerRadius() {
        if #available(macOS 26.0, *), let glass = panel.contentView as? NSGlassEffectView {
            glass.cornerRadius = cornerRadius
        } else {
            panel.contentView?.layer?.cornerRadius = cornerRadius
        }
    }
}

/// Suppresses the 32pt ghost titlebar safeAreaInsets inherited from `.titled + .fullSizeContentView`
/// on macOS 27 window-backed Liquid Glass panels so dropdown content sits cleanly at the top edge.
private final class ZeroSafeAreaContainerView: NSView {
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

private final class DropdownGlassWindow: NSPanel {
    /// Style bit enabling macOS 27 window-backed Liquid Glass (as used in Dinky's GlassPanel).
    static let windowGlassStyle = NSWindow.StyleMask(rawValue: UInt(1) << 36)

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Allow placing directly beneath the menu bar without AppKit pushing a titled window downward.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
