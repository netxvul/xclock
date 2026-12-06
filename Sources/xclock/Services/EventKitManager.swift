import AppKit
import EventKit
import Foundation
import Observation

@MainActor
@Observable
final class EventKitManager {
    static let shared = EventKitManager()

    private let store = EKEventStore()
    private var storeObserver: NSObjectProtocol?

    private(set) var calendarAuthStatus: EKAuthorizationStatus = .notDetermined
    private(set) var remindersAuthStatus: EKAuthorizationStatus = .notDetermined

    private(set) var calendarSources: [CalendarSourceInfo] = []
    private(set) var reminderLists: [CalendarSourceInfo] = []

    /// Keyed by SimpleDate (in the currently loaded display timezone).
    private(set) var itemsByDate: [SimpleDate: [AgendaItem]] = [:]
    private(set) var isLoading: Bool = false
    private(set) var lastErrorMessage: String?

    private var lastLoadedRange: (year: Int, month: Int, timeZoneID: String)?

    /// Today's events and unfinished reminders for the menu bar dot and countdown.
    private(set) var menuBarAgenda: MenuBarAgendaSnapshot = .empty
    private var menuBarRefreshTimer: Timer?

    private init() {
        refreshAuthorizationStatuses()
        if hasCalendarAccess || hasRemindersAccess {
            refreshSources()
        }
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleStoreChanged()
            }
        }
    }

    var hasCalendarAccess: Bool {
        calendarAuthStatus == .fullAccess
    }

    var hasRemindersAccess: Bool {
        remindersAuthStatus == .fullAccess
    }

    var isCalendarDenied: Bool {
        calendarAuthStatus == .denied || calendarAuthStatus == .restricted
    }

    var isRemindersDenied: Bool {
        remindersAuthStatus == .denied || remindersAuthStatus == .restricted
    }

    func refreshAuthorizationStatuses() {
        calendarAuthStatus = EKEventStore.authorizationStatus(for: .event)
        remindersAuthStatus = EKEventStore.authorizationStatus(for: .reminder)
    }

    // MARK: - On-Demand Authorization

    func requestCalendarAccess() async -> Bool {
        refreshAuthorizationStatuses()
        if isCalendarDenied {
            openPrivacySettings(reminders: false)
            return false
        }
        do {
            let granted = try await store.requestFullAccessToEvents()
            refreshAuthorizationStatuses()
            if granted {
                AppSettings.shared.calendarIntegrationEnabled = true
                refreshSources()
                await reloadLastMonthIfNeeded()
                await refreshMenuBarAgenda()
            }
            return granted
        } catch {
            lastErrorMessage = error.localizedDescription
            refreshAuthorizationStatuses()
            return false
        }
    }

    func requestRemindersAccess() async -> Bool {
        refreshAuthorizationStatuses()
        if isRemindersDenied {
            openPrivacySettings(reminders: true)
            return false
        }
        do {
            let granted = try await store.requestFullAccessToReminders()
            refreshAuthorizationStatuses()
            if granted {
                AppSettings.shared.remindersIntegrationEnabled = true
                refreshSources()
                await reloadLastMonthIfNeeded()
                await refreshMenuBarAgenda()
            }
            return granted
        } catch {
            lastErrorMessage = error.localizedDescription
            refreshAuthorizationStatuses()
            return false
        }
    }

    // MARK: - Sources Discovery

    func refreshSources() {
        refreshAuthorizationStatuses()
        if hasCalendarAccess {
            let cals = store.calendars(for: .event)
                .sorted { ($0.source?.title ?? "", $0.title) < ($1.source?.title ?? "", $1.title) }
            calendarSources = cals.map { cal in
                CalendarSourceInfo(
                    id: cal.calendarIdentifier,
                    title: cal.title,
                    accountName: cal.source?.title ?? "Local",
                    colorHex: cal.cgColor?.hexString ?? "#007AFF",
                    isReminderList: false
                )
            }
        } else {
            calendarSources = []
        }

        if hasRemindersAccess {
            let lists = store.calendars(for: .reminder)
                .sorted { ($0.source?.title ?? "", $0.title) < ($1.source?.title ?? "", $1.title) }
            reminderLists = lists.map { cal in
                CalendarSourceInfo(
                    id: cal.calendarIdentifier,
                    title: cal.title,
                    accountName: cal.source?.title ?? "Local",
                    colorHex: cal.cgColor?.hexString ?? "#007AFF",
                    isReminderList: true
                )
            }
        } else {
            reminderLists = []
        }
    }

    // MARK: - Fetch Month Events & Reminders

    func loadMonth(year: Int, month: Int, activeTimeZone: TimeZone, settings: AppSettings) async {
        refreshAuthorizationStatuses()
        lastLoadedRange = (year, month, activeTimeZone.identifier)

        let displayTZ = settings.convertEventsToActiveTimezone ? activeTimeZone : TimeZone.current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = displayTZ

        guard let monthStart = cal.date(from: DateComponents(year: year, month: month, day: 1)),
              let rangeStart = cal.date(byAdding: .day, value: -10, to: monthStart),
              let rangeEnd = cal.date(byAdding: .day, value: 45, to: monthStart) else {
            return
        }

        isLoading = true
        defer { isLoading = false }

        var bucket: [SimpleDate: [AgendaItem]] = [:]

        // 1. Calendar Events
        if settings.calendarIntegrationEnabled && hasCalendarAccess {
            let enabledCalendars = store.calendars(for: .event).filter {
                !settings.disabledCalendarIDs.contains($0.calendarIdentifier)
            }
            if !enabledCalendars.isEmpty {
                let predicate = store.predicateForEvents(withStart: rangeStart, end: rangeEnd, calendars: enabledCalendars)
                let ekEvents = store.events(matching: predicate)
                for ev in ekEvents {
                    let eventColorHex = ev.calendar.cgColor?.hexString ?? "#007AFF"
                    let videoURL = extractVideoURL(from: ev)
                    let subtitle = ev.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    if ev.isAllDay {
                        let startDay = SimpleDate.from(date: ev.startDate, in: displayTZ)
                        // EventKit all-day endDate is inclusive at 23:59:59 in local TZ.
                        let endDay = SimpleDate.from(date: ev.endDate, in: displayTZ)
                        var cursor = startDay
                        var guardDays = 0
                        while cursor <= endDay && guardDays < 31 {
                            let item = AgendaItem(
                                id: "ev-\(ev.eventIdentifier ?? UUID().uuidString)-\(cursor.isoKey)",
                                kind: .event,
                                title: ev.title ?? "(无标题)",
                                subtitle: subtitle,
                                calendarID: ev.calendar.calendarIdentifier,
                                calendarName: ev.calendar.title,
                                colorHex: eventColorHex,
                                startDate: ev.startDate,
                                endDate: ev.endDate,
                                isAllDay: true,
                                isCompleted: false,
                                isOverdue: false,
                                priority: 0,
                                videoMeetingURL: videoURL,
                                dayKey: cursor
                            )
                            bucket[cursor, default: []].append(item)
                            cursor = cursor.addingDays(1)
                            guardDays += 1
                        }
                    } else {
                        let dayKey = SimpleDate.from(date: ev.startDate, in: displayTZ)
                        let item = AgendaItem(
                            id: "ev-" + AgendaItem.menuBarMuteKey(eventIdentifier: ev.eventIdentifier ?? UUID().uuidString, start: ev.startDate),
                            kind: .event,
                            title: ev.title ?? "(无标题)",
                            subtitle: subtitle,
                            calendarID: ev.calendar.calendarIdentifier,
                            calendarName: ev.calendar.title,
                            colorHex: eventColorHex,
                            startDate: ev.startDate,
                            endDate: ev.endDate,
                            isAllDay: false,
                            isCompleted: false,
                            isOverdue: false,
                            priority: 0,
                            videoMeetingURL: videoURL,
                            dayKey: dayKey
                        )
                        bucket[dayKey, default: []].append(item)
                    }
                }
            }
        }

        // 2. Reminders
        if settings.remindersIntegrationEnabled && hasRemindersAccess {
            let enabledLists = store.calendars(for: .reminder).filter {
                !settings.disabledReminderListIDs.contains($0.calendarIdentifier)
            }
            if !enabledLists.isEmpty {
                let fetchedReminders = await fetchReminders(in: enabledLists, start: rangeStart, end: rangeEnd, includeCompleted: settings.showCompletedReminders)
                let now = Date()
                for rem in fetchedReminders {
                    guard let dueDate = dueDate(of: rem, fallbackTimeZone: displayTZ) else { continue }
                    guard dueDate >= rangeStart && dueDate <= rangeEnd else { continue }
                    let dayKey = SimpleDate.from(date: dueDate, in: displayTZ)
                    let colorHex = rem.calendar.cgColor?.hexString ?? "#007AFF"
                    let item = AgendaItem(
                        id: "rem-\(rem.calendarItemIdentifier)",
                        kind: .reminder,
                        title: rem.title ?? "(无标题)",
                        subtitle: rem.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                        calendarID: rem.calendar.calendarIdentifier,
                        calendarName: rem.calendar.title,
                        colorHex: colorHex,
                        startDate: dueDate,
                        endDate: nil,
                        isAllDay: rem.dueDateComponents?.hour == nil,
                        isCompleted: rem.isCompleted,
                        isOverdue: !rem.isCompleted && dueDate < now,
                        priority: rem.priority,
                        videoMeetingURL: nil,
                        dayKey: dayKey
                    )
                    bucket[dayKey, default: []].append(item)
                }
            }
        }

        // Sort each day's agenda: all-day first, then chronological.
        for key in bucket.keys {
            bucket[key]?.sort { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay && !rhs.isAllDay }
                let d1 = lhs.startDate ?? .distantFuture
                let d2 = rhs.startDate ?? .distantFuture
                if d1 != d2 { return d1 < d2 }
                return lhs.title < rhs.title
            }
        }

        itemsByDate = bucket
    }

    func items(for date: SimpleDate) -> [AgendaItem] {
        itemsByDate[date] ?? []
    }

    // MARK: - Two-Way Reminder Mutations

    func toggleReminderCompletion(itemID: String) async {
        guard hasRemindersAccess, itemID.hasPrefix("rem-") else { return }
        let rawID = String(itemID.dropFirst(4))
        guard let reminder = store.calendarItem(withIdentifier: rawID) as? EKReminder else { return }
        reminder.isCompleted.toggle()
        reminder.completionDate = reminder.isCompleted ? Date() : nil
        do {
            try store.save(reminder, commit: true)
            await reloadLastMonthIfNeeded()
            await refreshMenuBarAgenda()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    // MARK: - System App Links

    func openPrivacySettings(reminders: Bool) {
        let anchor = reminders ? "Privacy_Reminders" : "Privacy_Calendars"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSystemCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openSystemRemindersApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    // MARK: - Helpers

    private func handleStoreChanged() {
        refreshSources()
        Task {
            await reloadLastMonthIfNeeded()
            await refreshMenuBarAgenda()
        }
    }

    // MARK: - Menu Bar Agenda

    /// Loads the menu bar data now, then keeps it fresh: every 5 minutes (which also covers
    /// midnight), when the calendars change, and when a related setting changes.
    func startMenuBarAgendaUpdates() {
        Task { await refreshMenuBarAgenda() }
        menuBarRefreshTimer?.invalidate()
        menuBarRefreshTimer = Timer.scheduledTimer(withTimeInterval: 5 * 60, repeats: true) { _ in
            Task { @MainActor in await EventKitManager.shared.refreshMenuBarAgenda() }
        }
        // Let macOS batch this wake-up with others; the exact second does not matter.
        menuBarRefreshTimer?.tolerance = 30
        observeMenuBarAgendaSettings()
    }

    private func observeMenuBarAgendaSettings() {
        let settings = AppSettings.shared
        withObservationTracking {
            _ = settings.menuBarAgendaDot
            _ = settings.menuBarUpcomingEvent
            _ = settings.mutedMenuBarEventKeys
            _ = settings.calendarIntegrationEnabled
            _ = settings.remindersIntegrationEnabled
            _ = settings.disabledCalendarIDs
            _ = settings.disabledReminderListIDs
            _ = settings.convertEventsToActiveTimezone
            _ = settings.activeTimezoneID
        } onChange: {
            Task { @MainActor in
                let manager = EventKitManager.shared
                await manager.refreshMenuBarAgenda()
                manager.observeMenuBarAgendaSettings()
            }
        }
    }

    func refreshMenuBarAgenda() async {
        let settings = AppSettings.shared
        guard settings.menuBarAgendaDot || settings.menuBarUpcomingEvent else {
            if menuBarAgenda != .empty { menuBarAgenda = .empty }
            return
        }

        let tz = settings.convertEventsToActiveTimezone ? settings.activeTimezone.timeZone : TimeZone.current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let now = Date()
        let dayStart = cal.startOfDay(for: now)
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: dayStart) else { return }
        // A little past midnight so a meeting at 00:05 can be announced before midnight.
        let eventsEnd = tomorrow.addingTimeInterval(TimeInterval(MenuBarAgendaIndicator.upcomingLeadMinutes * 60))

        var snapshot = MenuBarAgendaSnapshot(timeZone: tz)

        // Forget muted occurrences that ended more than a day ago.
        let muted = settings.mutedMenuBarEventKeys
        let stillRelevant = muted.filter { key in
            guard let epoch = key.split(separator: "-").last.flatMap({ Double($0) }) else { return false }
            return epoch > now.addingTimeInterval(-2 * 24 * 60 * 60).timeIntervalSince1970
        }
        if stillRelevant != muted {
            settings.mutedMenuBarEventKeys = stillRelevant
        }

        if settings.calendarIntegrationEnabled && hasCalendarAccess {
            let calendars = store.calendars(for: .event).filter {
                !settings.disabledCalendarIDs.contains($0.calendarIdentifier)
            }
            if !calendars.isEmpty {
                let predicate = store.predicateForEvents(withStart: dayStart, end: eventsEnd, calendars: calendars)
                snapshot.events = store.events(matching: predicate)
                    .filter { !$0.isAllDay && $0.status != .canceled }
                    .filter { !muted.contains(AgendaItem.menuBarMuteKey(eventIdentifier: $0.eventIdentifier, start: $0.startDate)) }
                    .map {
                        MenuBarAgendaSnapshot.Event(
                            title: $0.title ?? "",
                            start: $0.startDate,
                            end: $0.endDate,
                            colorHex: $0.calendar.cgColor?.hexString ?? "#007AFF"
                        )
                    }
            }
        }

        if settings.remindersIntegrationEnabled && hasRemindersAccess {
            let lists = store.calendars(for: .reminder).filter {
                !settings.disabledReminderListIDs.contains($0.calendarIdentifier)
            }
            if !lists.isEmpty {
                // Unfinished reminders due today or earlier (overdue).
                let reminders: [EKReminder] = await withCheckedContinuation { continuation in
                    let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: tomorrow, calendars: lists)
                    store.fetchReminders(matching: predicate) { continuation.resume(returning: $0 ?? []) }
                }
                snapshot.reminders = reminders.compactMap { rem in
                    guard !rem.isCompleted, let due = dueDate(of: rem, fallbackTimeZone: tz) else { return nil }
                    return MenuBarAgendaSnapshot.Reminder(
                        due: due,
                        isAllDay: rem.dueDateComponents?.hour == nil,
                        day: SimpleDate.from(date: due, in: tz),
                        colorHex: rem.calendar.cgColor?.hexString ?? "#007AFF"
                    )
                }
            }
        }

        if snapshot != menuBarAgenda {
            menuBarAgenda = snapshot
        }
    }

    func reloadLastMonthIfNeeded() async {
        guard let last = lastLoadedRange else { return }
        let tz = TimeZone(identifier: last.timeZoneID) ?? AppSettings.shared.activeTimezone.timeZone
        await loadMonth(year: last.year, month: last.month, activeTimeZone: tz, settings: AppSettings.shared)
    }

    private func fetchReminders(in calendars: [EKCalendar], start: Date, end: Date, includeCompleted: Bool) async -> [EKReminder] {
        await withCheckedContinuation { continuation in
            let predicate: NSPredicate
            if includeCompleted {
                predicate = store.predicateForReminders(in: calendars)
            } else {
                predicate = store.predicateForIncompleteReminders(withDueDateStarting: start, ending: end, calendars: calendars)
            }
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: reminders ?? [])
            }
        }
    }

    private func dueDate(of reminder: EKReminder, fallbackTimeZone: TimeZone) -> Date? {
        guard var comps = reminder.dueDateComponents else { return nil }
        if comps.timeZone == nil {
            comps.timeZone = fallbackTimeZone
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = comps.timeZone ?? fallbackTimeZone
        if comps.hour == nil {
            comps.hour = 12
            comps.minute = 0
        }
        return cal.date(from: comps)
    }

    private func extractVideoURL(from event: EKEvent) -> URL? {
        let videoHosts = [
            "zoom.us", "meet.google.com", "teams.microsoft.com",
            "meeting.tencent.com", "vc.feishu.cn", "vc.larksuite.com",
            "webex.com", "dingtalk.com"
        ]
        if let url = event.url, let host = url.host?.lowercased(), videoHosts.contains(where: { host.contains($0) }) {
            return url
        }
        let haystack = [event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        guard !haystack.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(haystack.startIndex..<haystack.endIndex, in: haystack)
        for match in detector.matches(in: haystack, options: [], range: range) {
            if let url = match.url, let host = url.host?.lowercased(), videoHosts.contains(where: { host.contains($0) }) {
                return url
            }
        }
        return nil
    }
}
