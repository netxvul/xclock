import AppKit
import Foundation
import Observation

/// Precision-aligned clock driver.
/// Fires strictly on minute boundaries when idle & seconds are off, or second boundaries when needed.
@MainActor
@Observable
final class ClockEngine {
    static let shared = ClockEngine()

    private(set) var now: Date = Date()
    private(set) var colonVisible: Bool = true

    var onTick: (() -> Void)?

    private var timer: DispatchSourceTimer?
    private var isPopoverOpen: Bool = false
    private var lastSecondPrecision: Bool = false
    private var observers: [NSObjectProtocol] = []

    private init() {
        registerSystemNotifications()
        reschedule()
    }

    func setPopoverOpen(_ open: Bool) {
        guard isPopoverOpen != open else { return }
        isPopoverOpen = open
        now = Date()
        reschedule()
    }

    func refreshAndReschedule() {
        now = Date()
        colonVisible = true
        onTick?()
        reschedule()
    }

    private func needsSecondPrecision() -> Bool {
        let s = AppSettings.shared
        return s.showSeconds || s.flashColon || isPopoverOpen
    }

    private func reschedule() {
        timer?.cancel()
        timer = nil

        let perSecond = needsSecondPrecision()
        lastSecondPrecision = perSecond

        let current = Date()
        let interval = current.timeIntervalSince1970
        let delay: TimeInterval
        let repeating: TimeInterval

        if perSecond {
            let frac = interval - floor(interval)
            delay = max(0.02, 1.0 - frac + 0.005)
            repeating = 1.0
        } else {
            let secIntoMinute = interval.truncatingRemainder(dividingBy: 60.0)
            delay = max(0.05, 60.0 - secIntoMinute + 0.02)
            repeating = 60.0
        }

        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(
            deadline: .now() + delay,
            repeating: repeating,
            leeway: perSecond ? .milliseconds(15) : .milliseconds(80)
        )
        t.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.handleTick()
            }
        }
        t.resume()
        timer = t
    }

    private func handleTick() {
        now = Date()
        if AppSettings.shared.flashColon {
            colonVisible.toggle()
        } else {
            colonVisible = true
        }
        onTick?()

        // Realign if precision requirement changed (e.g. user toggled seconds or flashColon).
        if needsSecondPrecision() != lastSecondPrecision {
            reschedule()
        }
    }

    private func registerSystemNotifications() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        observers.append(
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshAndReschedule()
                }
            }
        )

        let nc = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, Notification.Name.NSSystemTimeZoneDidChange] {
            observers.append(
                nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in
                        self?.refreshAndReschedule()
                    }
                }
            )
        }
    }
}
