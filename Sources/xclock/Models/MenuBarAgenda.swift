import Foundation

/// Today's calendar data the menu bar needs: timed events and unfinished reminders.
/// Filled by `EventKitManager.refreshMenuBarAgenda()`; read by the menu bar title on every clock tick,
/// so the dot and the countdown follow the time without fetching again.
struct MenuBarAgendaSnapshot: Equatable {
    struct Event: Equatable {
        let title: String
        let start: Date
        let end: Date
        let colorHex: String
    }

    struct Reminder: Equatable {
        let due: Date
        let isAllDay: Bool
        let day: SimpleDate
        let colorHex: String
    }

    var events: [Event] = []
    var reminders: [Reminder] = []
    var timeZone: TimeZone = .current

    static let empty = MenuBarAgendaSnapshot()
}

/// What the menu bar shows after the time.
struct MenuBarAgendaIndicator: Equatable {
    /// Hex color of the dot, nil when no dot is shown.
    var dotColorHex: String?
    /// Whether the dot is red because a reminder is overdue.
    var isOverdue = false
    /// "周会 10分钟后" / "周会 进行中", nil when nothing starts soon.
    var upcomingText: String?

    static let overdueHex = "#FF3B30"

    /// A meeting is announced this many minutes before it starts…
    static let upcomingLeadMinutes = 15
    /// …and still shown as in progress for this many minutes after it started.
    static let inProgressMinutes = 5

    static func make(
        snapshot: MenuBarAgendaSnapshot,
        now: Date,
        showDot: Bool,
        showUpcoming: Bool,
        isChinese: Bool
    ) -> MenuBarAgendaIndicator {
        let tz = snapshot.timeZone
        let today = SimpleDate.from(date: now, in: tz)

        var indicator = MenuBarAgendaIndicator()

        // Upcoming or just-started event.
        var upcoming: MenuBarAgendaSnapshot.Event?
        if showUpcoming {
            let lead = TimeInterval(upcomingLeadMinutes * 60)
            let grace = TimeInterval(inProgressMinutes * 60)
            let sorted = snapshot.events.sorted { $0.start < $1.start }
            upcoming = sorted.first { $0.start > now && $0.start.timeIntervalSince(now) <= lead }
                ?? sorted.last { $0.start <= now && now < $0.start.addingTimeInterval(grace) && now < $0.end }
            if let event = upcoming {
                let title = shortened(event.title, isChinese: isChinese)
                if event.start > now {
                    let minutes = max(1, Int((event.start.timeIntervalSince(now) / 60).rounded(.up)))
                    indicator.upcomingText = isChinese ? "\(title) \(minutes)分钟后" : "\(title) in \(minutes)m"
                } else {
                    indicator.upcomingText = isChinese ? "\(title) 进行中" : "\(title) now"
                }
            }
        }

        if showDot {
            let remaining = snapshot.events
                .filter { $0.start > now && SimpleDate.from(date: $0.start, in: tz) == today }
                .sorted { $0.start < $1.start }
            let pending = snapshot.reminders
                .filter { $0.day <= today }
                .sorted { $0.due < $1.due }
            let overdue = pending.contains { $0.isAllDay ? $0.day < today : $0.due < now }

            if overdue {
                indicator.dotColorHex = overdueHex
                indicator.isOverdue = true
            } else if let hex = upcoming?.colorHex ?? remaining.first?.colorHex ?? pending.first?.colorHex {
                indicator.dotColorHex = hex
            }
        }

        return indicator
    }

    /// Keeps the menu bar short: at most 8 characters of the title.
    private static func shortened(_ title: String, isChinese: Bool) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = 8
        guard trimmed.count > limit else { return trimmed.isEmpty ? (isChinese ? "日程" : "Event") : trimmed }
        return String(trimmed.prefix(limit)) + "…"
    }
}
