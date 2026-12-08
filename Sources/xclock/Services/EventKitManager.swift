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
    /// Unfinished reminders due before today, however long ago: the ones that turn the menu bar dot red.
    /// `itemsByDate` only holds the loaded month, so the panel lists these under today.
    private(set) var overdueReminders: [AgendaItem] = []
    private(set) var isLoading: Bool = false
    private(set) var lastErrorMessage: String?

    private var lastLoadedRange: (year: Int, month: Int, timeZoneID: String)?
    /// Bumped by each month load and each menu bar refresh. A load that finds a newer number after an
    /// `await` drops its result, so a slow, older load cannot overwrite a newer one.
    private var monthLoadGeneration = 0
    private var menuBarGeneration = 0
    private var dayChangeObservers: [NSObjectProtocol] = []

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

    /// Write-only calendar access cannot read events, and asking again shows no prompt, so it is treated
    /// like a denial: the way forward is System Settings.
    var isCalendarDenied: Bool {
        calendarAuthStatus == .denied || calendarAuthStatus == .restricted || calendarAuthStatus == .writeOnly
    }

    var isRemindersDenied: Bool {
        remindersAuthStatus == .denied || remindersAuthStatus == .restricted || remindersAuthStatus == .writeOnly
    }

    private var untitled: String { L10n(settings: AppSettings.shared).t("（无标题）", "(No Title)") }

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
        monthLoadGeneration += 1
        let generation = monthLoadGeneration

        let displayTZ = settings.convertEventsToActiveTimezone ? activeTimeZone : TimeZone.current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = displayTZ

        guard let monthStart = cal.date(from: DateComponents(year: year, month: month, day: 1)),
              let rangeStart = cal.date(byAdding: .day, value: -10, to: monthStart),
              // Past the month grid's trailing days by the longest agenda (14 days), so the agenda
              // of any day shown in the grid is loaded.
              let rangeEnd = cal.date(byAdding: .day, value: 60, to: monthStart) else {
            return
        }

        isLoading = true
        defer { if generation == monthLoadGeneration { isLoading = false } }

        // All-day events float: their dates are calendar days, not instants, so they are read in the
        // system time zone (where EventKit puts their midnight) and never converted to the display zone.
        let rangeStartDay = SimpleDate.from(date: rangeStart, in: displayTZ)
        let rangeEndDay = SimpleDate.from(date: rangeEnd, in: displayTZ)

        var bucket: [SimpleDate: [AgendaItem]] = [:]
        var overdue: [AgendaItem] = []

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
                        let startDay = SimpleDate.from(date: ev.startDate, in: .current)
                        // EventKit all-day endDate is inclusive at 23:59:59 in local TZ.
                        let endDay = SimpleDate.from(date: ev.endDate, in: .current)
                        // Only the days inside the loaded range: a long event (a term, a trip) that began
                        // well before this month still shows on this month's days.
                        var cursor = max(startDay, rangeStartDay)
                        let lastDay = min(endDay, rangeEndDay)
                        while cursor <= lastDay {
                            let item = AgendaItem(
                                id: "ev-\(Self.stableID(of: ev))-\(cursor.isoKey)",
                                kind: .event,
                                title: ev.title ?? untitled,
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
                        }
                    } else {
                        let dayKey = SimpleDate.from(date: ev.startDate, in: displayTZ)
                        let item = AgendaItem(
                            id: "ev-" + AgendaItem.menuBarMuteKey(eventIdentifier: Self.stableID(of: ev), start: ev.startDate),
                            kind: .event,
                            title: ev.title ?? untitled,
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
                guard generation == monthLoadGeneration else { return }
                let now = Date()
                for rem in fetchedReminders {
                    guard let dueDate = dueDate(of: rem, fallbackTimeZone: displayTZ) else { continue }
                    guard dueDate >= rangeStart && dueDate <= rangeEnd else { continue }
                    let item = agendaItem(for: rem, dueDate: dueDate, displayTZ: displayTZ, now: now)
                    bucket[item.dayKey, default: []].append(item)
                }

                // Same lists and time zone as the menu bar dot, so whenever it is red the panel shows why.
                let today = SimpleDate.from(date: now, in: displayTZ)
                let pastDue = await fetchReminders(
                    matching: store.predicateForIncompleteReminders(
                        withDueDateStarting: nil,
                        ending: cal.startOfDay(for: now),
                        calendars: enabledLists
                    )
                )
                guard generation == monthLoadGeneration else { return }
                overdue = pastDue.compactMap { rem in
                    guard !rem.isCompleted, let dueDate = dueDate(of: rem, fallbackTimeZone: displayTZ) else { return nil }
                    let item = agendaItem(for: rem, dueDate: dueDate, displayTZ: displayTZ, now: now)
                    return item.dayKey < today ? item : nil
                }
                .sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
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

        guard generation == monthLoadGeneration else { return }
        itemsByDate = bucket
        overdueReminders = overdue
    }

    private func agendaItem(for rem: EKReminder, dueDate: Date, displayTZ: TimeZone, now: Date) -> AgendaItem {
        AgendaItem(
            id: "rem-\(rem.calendarItemIdentifier)",
            kind: .reminder,
            title: rem.title ?? untitled,
            subtitle: rem.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            calendarID: rem.calendar.calendarIdentifier,
            calendarName: rem.calendar.title,
            colorHex: rem.calendar.cgColor?.hexString ?? "#007AFF",
            startDate: dueDate,
            endDate: nil,
            isAllDay: rem.dueDateComponents?.hour == nil,
            isCompleted: rem.isCompleted,
            isOverdue: !rem.isCompleted && dueDate < now,
            priority: rem.priority,
            videoMeetingURL: nil,
            dayKey: SimpleDate.from(date: dueDate, in: displayTZ)
        )
    }

    /// `eventIdentifier` can be nil (an event still being saved, some delegate calendars). The calendar item
    /// identifier is always there, so ids and mute keys stay the same from one load to the next.
    private static func stableID(of event: EKEvent) -> String {
        event.eventIdentifier ?? event.calendarItemIdentifier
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
        observeDayAndTimeZoneChanges()
    }

    /// The 5-minute timer alone would leave yesterday's agenda in the menu bar for a few minutes after
    /// midnight, a time zone change or waking from sleep.
    private func observeDayAndTimeZoneChanges() {
        guard dayChangeObservers.isEmpty else { return }
        let refresh: @Sendable (Notification) -> Void = { _ in
            Task { @MainActor in await EventKitManager.shared.refreshMenuBarAgenda() }
        }
        let nc = NotificationCenter.default
        dayChangeObservers.append(nc.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh))
        dayChangeObservers.append(nc.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main, using: refresh))
        dayChangeObservers.append(
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh)
        )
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
        menuBarGeneration += 1
        let generation = menuBarGeneration
        guard settings.menuBarAgendaDot || settings.menuBarUpcomingEvent else {
            if menuBarAgenda != .empty { menuBarAgenda = .empty }
            return
        }

        // Access may have been granted or taken away in System Settings since the last look.
        let hadAccess = (hasCalendarAccess, hasRemindersAccess)
        refreshAuthorizationStatuses()
        if hadAccess != (hasCalendarAccess, hasRemindersAccess) {
            refreshSources()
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
                    .filter { !muted.contains(AgendaItem.menuBarMuteKey(eventIdentifier: Self.stableID(of: $0), start: $0.startDate)) }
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
                // A newer refresh (a setting changed while this one waited) has the final say.
                guard generation == menuBarGeneration else { return }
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

        guard generation == menuBarGeneration else { return }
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
        let incomplete = await fetchReminders(
            matching: store.predicateForIncompleteReminders(withDueDateStarting: start, ending: end, calendars: calendars)
        )
        guard includeCompleted else { return incomplete }
        // Completed reminders can only be filtered by completion date, not due date. Fetching every
        // reminder ever made is slow on a long history, so take those completed in the year before the
        // range or later; callers keep only the ones due inside the range.
        let completedSince = Calendar(identifier: .gregorian).date(byAdding: .year, value: -1, to: start) ?? start
        let completed = await fetchReminders(
            matching: store.predicateForCompletedReminders(withCompletionDateStarting: completedSince, ending: nil, calendars: calendars)
        )
        return incomplete + completed
    }

    private func fetchReminders(matching predicate: NSPredicate) async -> [EKReminder] {
        await withCheckedContinuation { continuation in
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
