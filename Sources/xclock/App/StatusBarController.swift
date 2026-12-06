import AppKit
import Observation
import SwiftUI

@MainActor
final class StatusBarController: NSObject {
    private enum DropdownMode {
        case calendar
        case worldClock
    }

    private let statusItem: NSStatusItem
    private let dropdownPanel: DropdownGlassPanel
    private var activeMode: DropdownMode?
    private var globalMouseMonitor: Any?
    private var lastAppearanceName: NSAppearance.Name?
    private var lastTitleKey: String?
    /// Bumped each time the panel opens from closed, so the hosted view starts fresh (today's month and day)
    /// instead of keeping the state SwiftUI kept in the reused hosting controller.
    private var openCount = 0
    private var localKeyMonitor: Any?
    private var appearanceObservation: NSKeyValueObservation?
    private var spaceObserver: NSObjectProtocol?

    override init() {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.dropdownPanel = DropdownGlassPanel(cornerRadius: 18)
        super.init()

        statusItem.autosaveName = "com.netxvul.xclock.statusitem"
        configureStatusButton()
        startObservingSettingsClockAndAppearance()
        updateTitle()
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusBarClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .noImage
    }

    // MARK: - Reactive Observation (Settings, Clock, Menu Bar Appearance)

    private func startObservingSettingsClockAndAppearance() {
        ClockEngine.shared.onTick = { [weak self] in
            self?.updateTitle()
        }

        if let button = statusItem.button {
            // Setting the title makes the status bar redraw the button and report its appearance
            // again, unchanged. Reacting to that by setting the title again looped without end
            // (the cause of near 100% CPU), so only a real light/dark change updates the title.
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] button, _ in
                let name = button.effectiveAppearance.name
                Task { @MainActor in
                    guard let self, name != self.lastAppearanceName else { return }
                    self.updateTitle()
                }
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateTitle()
                if self?.dropdownPanel.isVisible == true {
                    self?.closeDropdown()
                }
            }
        }

        observeSettingsLoop()
    }

    private func observeSettingsLoop() {
        let settings = AppSettings.shared
        withObservationTracking {
            _ = settings.activeTimezoneID
            _ = settings.favorites
            _ = settings.showMonthDay
            _ = settings.showWeekday
            _ = settings.use24Hour
            _ = settings.showAmPm
            _ = settings.showSeconds
            _ = settings.flashColon
            _ = settings.prefixStyle
            _ = settings.menuBarLocale
            _ = settings.uiLanguage
            _ = settings.menuBarAgendaDot
            _ = settings.menuBarUpcomingEvent
            _ = EventKitManager.shared.menuBarAgenda
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateTitle()
                self?.observeSettingsLoop()
            }
        }
    }

    func updateTitle() {
        guard let button = statusItem.button else { return }
        lastAppearanceName = button.effectiveAppearance.name
        let clock = ClockEngine.shared
        let settings = AppSettings.shared
        let agenda = MenuBarAgendaIndicator.make(
            snapshot: EventKitManager.shared.menuBarAgenda,
            now: clock.now,
            showDot: settings.menuBarAgendaDot,
            showUpcoming: settings.menuBarUpcomingEvent,
            isChinese: settings.isChineseMenuBar
        )
        let title = MenuBarFormatter.attributedMenuBarTitle(
            for: clock.now,
            settings: settings,
            colonVisible: clock.colonVisible,
            appearance: button.effectiveAppearance,
            agenda: agenda
        )
        // Every assignment makes the status bar re-render the item on every display, so skip
        // one that would draw exactly what is already there.
        let key = [
            title.string,
            settings.prefixStyle.rawValue,
            settings.activeTimezone.alias,
            lastAppearanceName?.rawValue ?? "",
            clock.colonVisible ? "1" : "0",
            String(describing: agenda)
        ].joined(separator: "\u{1F}")
        guard key != lastTitleKey else { return }
        lastTitleKey = key
        button.attributedTitle = title
    }

    // MARK: - Click Handling

    @objc private func handleStatusBarClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            toggleDropdown(mode: .calendar)
            return
        }

        let isRightClick = event.type == .rightMouseUp
            || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))

        let swapped = AppSettings.shared.swapMouseButtons
        let targetMode: DropdownMode
        if isRightClick {
            targetMode = swapped ? .calendar : .worldClock
        } else {
            targetMode = swapped ? .worldClock : .calendar
        }

        toggleDropdown(mode: targetMode)
    }

    private func toggleDropdown(mode: DropdownMode) {
        if dropdownPanel.isVisible {
            if activeMode == mode {
                closeDropdown()
            } else {
                showDropdown(mode: mode)
            }
        } else {
            showDropdown(mode: mode)
        }
    }

    private func showDropdown(mode: DropdownMode) {
        guard let button = statusItem.button else { return }
        if !dropdownPanel.isVisible { openCount += 1 }
        activeMode = mode

        let rootView: AnyView
        switch mode {
        case .calendar:
            rootView = AnyView(
                CalendarPopoverView(
                    onSwitchToWorldClock: { [weak self] in
                        self?.showDropdown(mode: .worldClock)
                    },
                    onOpenSettings: { [weak self] tab in
                        self?.closeDropdown()
                        SettingsWindowController.show(tab: tab)
                    },
                    onPreferredSizeChanged: { [weak self] in
                        guard let self else { return }
                        DispatchQueue.main.async {
                            self.dropdownPanel.updateSizeIfVisible(anchoredTo: self.statusItem.button)
                        }
                    }
                )
                .id(openCount)
            )
        case .worldClock:
            rootView = AnyView(
                WorldClockPopoverView(
                    onSwitchToCalendar: { [weak self] in
                        self?.showDropdown(mode: .calendar)
                    },
                    onOpenSettings: { [weak self] tab in
                        self?.closeDropdown()
                        SettingsWindowController.show(tab: tab)
                    },
                    onQuit: {
                        NSApp.terminate(nil)
                    }
                )
                .id(openCount)
            )
        }

        dropdownPanel.setRootView(rootView)
        ClockEngine.shared.setPopoverOpen(true)
        button.highlight(true)
        dropdownPanel.show(anchoredTo: button)
        installDismissMonitors()
    }

    func closeDropdown() {
        activeMode = nil
        statusItem.button?.highlight(false)
        removeDismissMonitors()
        ClockEngine.shared.setPopoverOpen(false)
        dropdownPanel.hide()
    }

    // MARK: - Dismissal Monitors (Outside Click & Esc)

    private func installDismissMonitors() {
        removeDismissMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.dropdownPanel.isVisible else { return }
                let mouseLoc = NSEvent.mouseLocation
                // Ignore clicks inside the panel itself or on the status button (which handles toggling).
                if self.dropdownPanel.panel.frame.contains(mouseLoc) { return }
                if let button = self.statusItem.button,
                   let btnWin = button.window {
                    let btnRect = btnWin.convertToScreen(button.convert(button.bounds, to: nil))
                    if btnRect.contains(mouseLoc) { return }
                }
                self.closeDropdown()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.dropdownPanel.isVisible == true { // Esc
                Task { @MainActor in self?.closeDropdown() }
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }
}
