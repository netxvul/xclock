import AppKit
import SwiftUI

private enum AgendaFilter: String, CaseIterable, Identifiable {
    case all
    case events
    case reminders

    var id: Self { self }
}

struct CalendarPopoverView: View {
    let onSwitchToWorldClock: () -> Void
    let onOpenSettings: (SettingsTab) -> Void
    var onPreferredSizeChanged: (() -> Void)? = nil

    @State private var settings = AppSettings.shared
    @State private var clock = ClockEngine.shared
    @State private var holidays = ChinaHolidayService.shared
    @State private var eventKit = EventKitManager.shared

    @State private var displayedYear: Int
    @State private var displayedMonth: Int
    @State private var selectedDate: SimpleDate
    @State private var agendaFilter: AgendaFilter = .all
    @State private var hoveredEventID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        onSwitchToWorldClock: @escaping () -> Void,
        onOpenSettings: @escaping (SettingsTab) -> Void,
        onPreferredSizeChanged: (() -> Void)? = nil
    ) {
        self.onSwitchToWorldClock = onSwitchToWorldClock
        self.onOpenSettings = onOpenSettings
        self.onPreferredSizeChanged = onPreferredSizeChanged
        let today = SimpleDate.from(date: Date(), in: AppSettings.shared.activeTimezone.timeZone)
        _displayedYear = State(initialValue: today.year)
        _displayedMonth = State(initialValue: today.month)
        _selectedDate = State(initialValue: today)
    }

    private var l10n: L10n { L10n(settings: settings) }
    private var activeZone: FavoriteTimezone { settings.activeTimezone }
    private var todayInZone: SimpleDate { SimpleDate.from(date: clock.minuteNow, in: activeZone.timeZone) }
    private var showLunar: Bool { settings.showLunarCalendar }
    private var showStatutory: Bool { settings.shouldShowStatutoryForActiveTimezone }

    private var weekdayLabels: [(label: String, isWeekend: Bool)] {
        if settings.weekStart == .monday {
            return settings.isChineseUI
                ? [("一", false), ("二", false), ("三", false), ("四", false), ("五", false), ("六", true), ("日", true)]
                : [("Mo", false), ("Tu", false), ("We", false), ("Th", false), ("Fr", false), ("Sa", true), ("Su", true)]
        } else {
            return settings.isChineseUI
                ? [("日", true), ("一", false), ("二", false), ("三", false), ("四", false), ("五", false), ("六", true)]
                : [("Su", true), ("Mo", false), ("Tu", false), ("We", false), ("Th", false), ("Fr", false), ("Sa", true)]
        }
    }

    private var monthGridDates: [SimpleDate] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let first = SimpleDate(year: displayedYear, month: displayedMonth, day: 1)
        let firstWd = first.weekday
        let leading: Int
        if settings.weekStart == .monday {
            leading = (firstWd == 1) ? 6 : (firstWd - 2)
        } else {
            leading = firstWd - 1
        }
        let firstDt = cal.date(from: DateComponents(year: displayedYear, month: displayedMonth, day: 1, hour: 12)) ?? Date()
        let daysInMonth = cal.range(of: .day, in: .month, for: firstDt)?.count ?? 30
        let cellCount = (leading + daysInMonth) <= 35 ? 35 : 42

        return (0..<cellCount).map { idx in
            first.addingDays(idx - leading)
        }
    }

    private var monthRows: [[SimpleDate]] {
        stride(from: 0, to: monthGridDates.count, by: 7).map { start in
            Array(monthGridDates[start..<min(start + 7, monthGridDates.count)])
        }
    }

    var body: some View {
        LiquidGlassGroup(spacing: 10) {
            VStack(spacing: 10) {
                headerSection
                weekdayHeader
                calendarGrid
                selectedDayDetailCard
                agendaSection
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(width: settings.showWeekNumbers ? 392 : 366)
        .task(id: "\(displayedYear)-\(displayedMonth)-\(activeZone.id)-\(settings.convertEventsToActiveTimezone)-\(settings.showCompletedReminders)-\(settings.calendarIntegrationEnabled)-\(settings.remindersIntegrationEnabled)-\(settings.disabledCalendarIDs.sorted())-\(settings.disabledReminderListIDs.sorted())") {
            await eventKit.loadMonth(
                year: displayedYear,
                month: displayedMonth,
                activeTimeZone: activeZone.timeZone,
                settings: settings
            )
            onPreferredSizeChanged?()
        }
        .onChange(of: settings.activeTimezoneID) { _, _ in
            let nextToday = SimpleDate.from(date: clock.minuteNow, in: activeZone.timeZone)
            displayedYear = nextToday.year
            displayedMonth = nextToday.month
            selectedDate = nextToday
            onPreferredSizeChanged?()
        }
        .onChange(of: todayInZone) { oldToday, newToday in
            // Left open past midnight: follow the new day, unless the user had moved away from today.
            guard selectedDate == oldToday else { return }
            if displayedYear == oldToday.year && displayedMonth == oldToday.month {
                displayedYear = newToday.year
                displayedMonth = newToday.month
            }
            selectedDate = newToday
        }
        .onChange(of: displayedMonth) { _, _ in onPreferredSizeChanged?() }
        .onChange(of: agendaFilter) { _, _ in onPreferredSizeChanged?() }
        .onChange(of: selectedDate) { _, _ in onPreferredSizeChanged?() }
        .onChange(of: settings.agendaDayCount) { _, _ in onPreferredSizeChanged?() }
        .onChange(of: settings.showCompletedReminders) { _, _ in onPreferredSizeChanged?() }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(monthTitle)
                        .font(.system(size: 16.5, weight: .bold))
                        .tracking(-0.3)
                        .monospacedDigit()

                    if showLunar {
                        let mid = LunarCalendarService.lunarInfo(
                            for: SimpleDate(year: displayedYear, month: displayedMonth, day: 15),
                            includeSolarTerms: false
                        )
                        Text("\(mid.ganZhiYear) · \(mid.zodiac)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                            )
                    } else {
                        Text("\(activeZone.alias) · \(activeZone.utcOffsetString(at: clock.minuteNow))")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                    }
                }

                Text(headerSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            // Rounded-rectangle month stepper
            HStack(spacing: 2) {
                Button { stepMonth(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .roundedDropdownButton(.subtle, cornerRadius: 6, horizontalPadding: 0, verticalPadding: 0)
                .accessibilityLabel(l10n.t("上个月", "Previous Month"))

                Button { jumpToToday() } label: {
                    Text(l10n.today)
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(height: 22)
                }
                .roundedDropdownButton(.subtle, cornerRadius: 6, horizontalPadding: 7, verticalPadding: 0)

                Button { stepMonth(1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .roundedDropdownButton(.subtle, cornerRadius: 6, horizontalPadding: 0, verticalPadding: 0)
                .accessibilityLabel(l10n.t("下个月", "Next Month"))
            }
            .padding(2.5)
            .liquidGlassCard(cornerRadius: 8)
        }
    }

    private var monthTitle: String {
        if settings.isChineseUI {
            return "\(displayedYear)年 \(displayedMonth)月"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM yyyy"
        let dt = SimpleDate(year: displayedYear, month: displayedMonth, day: 15).noonDate(in: TimeZone(secondsFromGMT: 0)!)
        return formatter.string(from: dt)
    }

    private var headerSubtitle: String {
        let city = activeZone.displayName(isChinese: settings.isChineseUI)
        if showLunar && showStatutory {
            return l10n.t("\(city) · 农历与法定节假日", "\(city) · Lunar & CN Holidays")
        } else if showLunar {
            return l10n.t(
                "\(city) · 当地今日 \(todayInZone.month)月\(todayInZone.day)日",
                "\(city) · Local today \(todayInZone.month)/\(todayInZone.day)"
            )
        } else {
            return l10n.t(
                "\(city) · 当地今日 \(todayInZone.month)月\(todayInZone.day)日 \(MenuBarFormatter.weekdayShort(todayInZone.weekday, isChinese: true))",
                "\(city) · Today \(MenuBarFormatter.weekdayShort(todayInZone.weekday, isChinese: false)) \(todayInZone.month)/\(todayInZone.day)"
            )
        }
    }

    // MARK: - Weekday Row & Grid

    private var weekdayHeader: some View {
        HStack(spacing: 3) {
            if settings.showWeekNumbers {
                Text(l10n.t("周", "Wk"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
            }
            ForEach(Array(weekdayLabels.enumerated()), id: \.offset) { _, item in
                Text(item.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(item.isWeekend ? .tertiary : .secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var calendarGrid: some View {
        VStack(spacing: 3) {
            ForEach(Array(monthRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 3) {
                    if settings.showWeekNumbers, !row.isEmpty {
                        let week = weekNumber(forRow: row)
                        Text("\(week)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                            .frame(maxHeight: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            )
                            .help(l10n.t("第 \(week) 周（ISO 8601）", "Week \(week) (ISO 8601)"))
                    }
                    ForEach(row) { day in
                        dayCell(for: day)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func dayCell(for day: SimpleDate) -> some View {
        let isOutside = day.month != displayedMonth
        let isToday = day == todayInZone
        let isSelected = day == selectedDate && !isToday
        let lunar = showLunar ? LunarCalendarService.lunarInfo(for: day, includeSolarTerms: settings.showSolarTerms) : nil
        let holiday = showStatutory ? holidays.holiday(for: day) : nil
        let dayItems = eventKit.items(for: day)
        let hasEventData = (settings.calendarIntegrationEnabled && eventKit.hasCalendarAccess)
            || (settings.remindersIntegrationEnabled && eventKit.hasRemindersAccess)

        Button {
            selectedDate = day
            if day.month != displayedMonth || day.year != displayedYear {
                displayedYear = day.year
                displayedMonth = day.month
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 1) {
                    Text("\(day.day)")
                        .font(.system(size: 13.5, weight: isToday || isSelected ? .bold : .semibold))
                        .monospacedDigit()
                        .foregroundStyle(dayNumberColor(day: day, isToday: isToday))

                    if let lunar {
                        let sub = lunarSubLabel(lunar)
                        Text(sub.text)
                            .font(.system(size: 9, weight: sub.isHighlight ? .semibold : .regular))
                            .foregroundStyle(isToday ? Color.white.opacity(0.9) : sub.color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    if settings.showCalendarDots && hasEventData {
                        HStack(spacing: 2.5) {
                            ForEach(Array(dayItems.prefix(3))) { item in
                                if item.kind == .reminder {
                                    Circle()
                                        .strokeBorder(isToday ? Color.white.opacity(0.92) : item.color, lineWidth: 1.2)
                                        .frame(width: 4.2, height: 4.2)
                                } else {
                                    Circle()
                                        .fill(isToday ? Color.white.opacity(0.92) : item.color)
                                        .frame(width: 4.2, height: 4.2)
                                }
                            }
                        }
                        .frame(height: 5)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: showLunar ? 48 : 39)

                if let holiday {
                    Text(holiday.isOffDay ? "休" : "班")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(isToday ? Color.white : (holiday.isOffDay ? Color.green : Color.red))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(isToday
                                    ? Color.white.opacity(0.24)
                                    : (holiday.isOffDay ? Color.green.opacity(0.16) : Color.red.opacity(0.16)))
                        )
                        .padding(.top, 2)
                        .padding(.trailing, 2)
                }
            }
            .background(cellBackground(isToday: isToday, isSelected: isSelected, holiday: holiday))
            // A plain button only hit-tests its visible pixels, so without this the clear cell
            // background ignores clicks and only the digits are clickable. Make the whole cell clickable.
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .opacity(isOutside ? 0.34 : 1.0)
        }
        .buttonStyle(.plain)
    }

    private func dayNumberColor(day: SimpleDate, isToday: Bool) -> Color {
        if isToday { return .white }
        if day.isWeekend { return .secondary }
        return .primary
    }

    private func lunarSubLabel(_ lunar: LunarInfo) -> (text: String, color: Color, isHighlight: Bool) {
        if let fest = lunar.traditionalFestival {
            return (fest, Color(red: 0.85, green: 0.25, blue: 0.22), true)
        }
        if let term = lunar.solarTerm {
            return (term, Color.accentColor, true)
        }
        if lunar.isFirstDayOfMonth {
            return (lunar.monthName, Color.primary, true)
        }
        return (lunar.dayName, Color.secondary, false)
    }

    @ViewBuilder
    private func cellBackground(isToday: Bool, isSelected: Bool, holiday: HolidayEntry?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        if isToday {
            shape.fill(Color.accentColor)
        } else if isSelected {
            shape.fill(Color.accentColor.opacity(0.15))
        } else if let holiday {
            shape.fill(holiday.isOffDay ? Color.green.opacity(0.10) : Color.red.opacity(0.08))
        } else {
            shape.fill(Color.clear)
        }
    }

    // MARK: - Selected Day Detail Card

    private var selectedDayDetailCard: some View {
        let lunar = showLunar ? LunarCalendarService.lunarInfo(for: selectedDate, includeSolarTerms: settings.showSolarTerms) : nil
        let holiday = showStatutory ? holidays.holiday(for: selectedDate) : nil
        let upcoming = (showStatutory && settings.showHolidayCountdown) ? holidays.nextUpcomingHoliday(after: todayInZone) : nil
        let wdText = MenuBarFormatter.weekdayShort(selectedDate.weekday, isChinese: settings.isChineseUI)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                if let lunar {
                    Text(settings.isChineseUI
                         ? "\(selectedDate.month)月\(selectedDate.day)日 \(wdText) · \(lunar.monthName)\(lunar.dayName)"
                         : "\(wdText), \(selectedDate.year)-\(String(format: "%02d-%02d", selectedDate.month, selectedDate.day)) · \(lunar.monthName)\(lunar.dayName)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                } else {
                    Text(settings.isChineseUI
                         ? "\(selectedDate.month)月\(selectedDate.day)日 \(wdText)"
                         : "\(wdText), \(selectedDate.year)-\(String(format: "%02d-%02d", selectedDate.month, selectedDate.day))")
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                }

                Spacer(minLength: 4)

                if let holiday {
                    roundedTag(
                        text: holiday.isOffDay ? l10n.t("法定休假", "Holiday") : l10n.t("调休上班", "Workday"),
                        color: holiday.isOffDay ? .green : .red
                    )
                } else if let term = lunar?.solarTerm {
                    roundedTag(text: l10n.t("节气 · \(term)", term), color: .accentColor)
                } else if let fest = lunar?.traditionalFestival {
                    roundedTag(text: fest, color: .orange)
                } else if let upcoming {
                    roundedTag(
                        text: l10n.t("距\(upcoming.name) \(upcoming.daysRemaining) 天", "\(upcoming.name) in \(upcoming.daysRemaining)d"),
                        color: .accentColor
                    )
                } else {
                    Text(MenuBarFormatter.relativeDayAndDiffLabel(for: activeZone, at: clock.minuteNow, isChinese: settings.isChineseUI))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.07)))
                }
            }

            HStack {
                Text(selectedDaySubtitle(lunar: lunar, holiday: holiday))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let lunar {
                    Text(lunar.ganZhiYear)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        // Flat: no glass card of its own, it sits on the panel's single glass surface.
        .padding(.horizontal, 8)
        .padding(.top, 2)
    }

    private func selectedDaySubtitle(lunar: LunarInfo?, holiday: HolidayEntry?) -> String {
        if let detail = holidays.holidayDetailText(for: selectedDate, isChinese: settings.isChineseUI), showStatutory {
            return detail
        }
        if let term = lunar?.solarTerm {
            return l10n.t("二十四节气「\(term)」", "Solar Term: \(term)")
        }
        let nowStr = MenuBarFormatter.timeString(
            for: clock.minuteNow,
            in: activeZone.timeZone,
            use24Hour: settings.use24Hour,
            showAmPm: settings.showAmPm,
            showSeconds: false,
            isChinese: settings.isChineseUI
        )
        return "\(activeZone.id) · \(nowStr) (\(activeZone.utcOffsetString(at: clock.minuteNow)))"
    }

    private func roundedTag(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.opacity(0.15)))
    }

    // MARK: - EventKit Agenda Section (Plan B: timeline on the panel's single glass surface)
    //
    // Events and timed reminders share one vertical timeline, sorted by time, with a red "now" line.
    // Reminders without a time go at the end. Rows are not glass cards: they sit directly on the
    // panel glass, like the world clock rows. Glass is kept for controls only: the native segmented
    // filter and the "Join" meeting button. Reminders can be checked off here but not created.

    private enum TimelineEntry: Identifiable {
        case event(AgendaItem)
        case task(AgendaItem)
        case now

        var id: String {
            switch self {
            case .event(let item), .task(let item): return item.id
            case .now: return "timeline-now"
            }
        }
    }

    private struct AgendaDay: Identifiable {
        let date: SimpleDate
        /// Unfinished reminders from earlier days; only today carries them.
        let overdue: [AgendaItem]
        let allDayEvents: [AgendaItem]
        let entries: [TimelineEntry]
        var id: String { date.isoKey }
        var isEmpty: Bool { overdue.isEmpty && allDayEvents.isEmpty && entries.isEmpty }
    }

    @ViewBuilder
    private var agendaSection: some View {
        let calReady = settings.calendarIntegrationEnabled && eventKit.hasCalendarAccess
        let remReady = settings.remindersIntegrationEnabled && eventKit.hasRemindersAccess

        if !calReady && !remReady {
            permissionOnboardingCard
        } else {
            let dayCount = AppSettings.clampedAgendaDayCount(settings.agendaDayCount)
            let dates = (0..<dayCount).map { selectedDate.addingDays($0) }
            let allItems = dates.flatMap { eventKit.items(for: $0) }
            let overdueToday = (remReady && dates.contains(todayInZone)) ? eventKit.overdueReminders : []
            let eventCount = calReady ? allItems.filter { $0.kind == .event }.count : 0
            let reminderCount = remReady ? allItems.filter { $0.kind == .reminder }.count + overdueToday.count : 0
            // The All / Events / Tasks picker is optional (Settings › Events & Reminders); without it, list everything.
            let showsFilter = calReady && remReady && settings.showAgendaFilter
            let filter: AgendaFilter = showsFilter ? agendaFilter : .all
            let showEvents = calReady && filter != .reminders
            let showTasks = remReady && filter != .events
            let displayTZ = settings.convertEventsToActiveTimezone ? activeZone.timeZone : TimeZone.current
            let days: [AgendaDay] = dates.map { date in
                let items = eventKit.items(for: date)
                let events = showEvents ? items.filter { $0.kind == .event } : []
                let reminders = showTasks ? items.filter { $0.kind == .reminder } : []
                return AgendaDay(
                    date: date,
                    overdue: (showTasks && date == todayInZone) ? overdueToday : [],
                    allDayEvents: events.filter { $0.isAllDay },
                    entries: timelineEntries(
                        events: events.filter { !$0.isAllDay },
                        reminders: reminders,
                        on: date
                    )
                )
            }

            // Nothing at all in these days: no picker and no "没有安排" line, just the calendar.
            if eventCount + reminderCount > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    if showsFilter {
                        Picker(l10n.t("筛选", "Filter"), selection: $agendaFilter) {
                            Text("\(l10n.t("全部", "All")) \(eventCount + reminderCount)").tag(AgendaFilter.all)
                            Text("\(l10n.t("日程", "Events")) \(eventCount)").tag(AgendaFilter.events)
                            Text("\(l10n.t("任务", "Tasks")) \(reminderCount)").tag(AgendaFilter.reminders)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            // The selected day is always listed (with "没有安排" when empty);
                            // the following days only when they have something.
                            ForEach(days.filter { $0.date == selectedDate || !$0.isEmpty }) { day in
                                    agendaDayHeader(day.date)
                                        .padding(.top, day.date == selectedDate ? 0 : 6)
                                    if !day.overdue.isEmpty {
                                        overdueGroup(day.overdue, displayTZ: displayTZ)
                                            .padding(.bottom, 2)
                                    }
                                    if !day.allDayEvents.isEmpty {
                                        allDayStrip(day.allDayEvents)
                                            .padding(.bottom, 2)
                                    }
                                    if day.isEmpty {
                                        Text(l10n.t("没有安排", "Nothing scheduled"))
                                            .font(.system(size: 11))
                                            .foregroundStyle(.tertiary)
                                            .padding(.leading, 12)
                                            .padding(.vertical, 3)
                                    }
                                    ForEach(Array(day.entries.enumerated()), id: \.element.id) { index, entry in
                                        let isFirst = index == 0
                                        let isLast = index == day.entries.count - 1
                                        switch entry {
                                        case .event(let item):
                                            timelineEventRow(item, displayTZ: displayTZ, isFirst: isFirst, isLast: isLast)
                                        case .task(let item):
                                            timelineTaskRow(item, day: day.date, displayTZ: displayTZ, isFirst: isFirst, isLast: isLast)
                                        case .now:
                                            timelineNowRow(displayTZ: displayTZ, isFirst: isFirst, isLast: isLast)
                                        }
                                    }
                                }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: 300)
                    .scrollEdgeEffectStyleSoftIfAvailable()
                }
            }
        }
    }

    /// Unfinished reminders from earlier days, listed under today: they are what turns the menu bar dot red.
    private func overdueGroup(_ items: [AgendaItem], displayTZ: TimeZone) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(l10n.t("已逾期", "Overdue")) \(items.count)")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.red)
                .padding(.leading, 12)
                .padding(.vertical, 2)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                timelineTaskRow(
                    item,
                    day: item.dayKey,
                    displayTZ: displayTZ,
                    isFirst: index == 0,
                    isLast: index == items.count - 1,
                    showsDueDate: true
                )
            }
        }
    }

    /// "今天 · 12月5日 周六" / "明天 · …" / "后天 · …", or just the date for other days.
    private func agendaDayHeader(_ day: SimpleDate) -> some View {
        let offset = todayInZone.daysUntil(day)
        let relative: String? = {
            switch offset {
            case 0: return l10n.t("今天", "Today")
            case 1: return l10n.t("明天", "Tomorrow")
            case 2: return settings.isChineseUI ? "后天" : nil
            case -1: return l10n.t("昨天", "Yesterday")
            default: return nil
            }
        }()
        let date = settings.isChineseUI
            ? "\(day.month)月\(day.day)日 \(MenuBarFormatter.weekdayShort(day.weekday, isChinese: true))"
            : "\(MenuBarFormatter.weekdayShort(day.weekday, isChinese: false)) \(day.month)/\(day.day)"
        return HStack(spacing: 5) {
            if let relative {
                Text(relative)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(offset == 0 ? Color.accentColor : Color.primary)
            }
            Text(date)
                .font(.system(size: 11, weight: relative == nil ? .bold : .medium))
                .foregroundStyle(relative == nil ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                .monospacedDigit()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    /// Timed events and reminders sorted by time, the "now" line before the first item that has not
    /// started yet (only on today), then reminders without a time.
    private func timelineEntries(events: [AgendaItem], reminders: [AgendaItem], on day: SimpleDate) -> [TimelineEntry] {
        let timedReminders = reminders.filter { !$0.isAllDay && $0.startDate != nil }
        let untimedReminders = reminders.filter { $0.isAllDay || $0.startDate == nil }

        let timed: [TimelineEntry] = (events.map { TimelineEntry.event($0) } + timedReminders.map { TimelineEntry.task($0) })
            .sorted { lhs, rhs in
                let d1 = timelineDate(lhs) ?? .distantFuture
                let d2 = timelineDate(rhs) ?? .distantFuture
                if d1 != d2 { return d1 < d2 }
                return lhs.id < rhs.id
            }

        var result = timed
        if day == todayInZone && !timed.isEmpty {
            let now = clock.minuteNow
            let index = timed.firstIndex(where: { (timelineDate($0) ?? .distantFuture) > now }) ?? timed.count
            result.insert(.now, at: index)
        }
        result += untimedReminders.map { TimelineEntry.task($0) }
        return result
    }

    private func timelineDate(_ entry: TimelineEntry) -> Date? {
        switch entry {
        case .event(let item), .task(let item): return item.startDate
        case .now: return nil
        }
    }

    // MARK: Timeline rows

    private var agendaTimeColumnWidth: CGFloat { 52 }
    private var timelineNodeWidth: CGFloat { 18 }

    private var timelineRailSegment: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1.5)
    }

    /// The node column of a timeline row: rail above, the node, rail below.
    /// The rail is split around the node so hollow task rings stay clean on the glass.
    private func timelineNodeColumn<Node: View>(
        isFirst: Bool,
        isLast: Bool,
        topInset: CGFloat,
        @ViewBuilder node: () -> Node
    ) -> some View {
        VStack(spacing: 0) {
            timelineRailSegment
                .frame(height: topInset)
                .opacity(isFirst ? 0 : 1)
            node()
                .padding(.vertical, 2)
            timelineRailSegment
                .frame(maxHeight: .infinity)
                .opacity(isLast ? 0 : 1)
        }
        .frame(width: timelineNodeWidth)
    }

    private func timelineEventRow(_ item: AgendaItem, displayTZ: TimeZone, isFirst: Bool, isLast: Bool) -> some View {
        let endOrStart = item.endDate ?? item.startDate ?? .distantFuture
        let isPast = endOrStart < clock.minuteNow
        let startText = item.startDate.map { agendaClockText($0, in: displayTZ) } ?? ""
        let range = item.endDate.map { "\(startText)–\(agendaClockText($0, in: displayTZ))" } ?? startText
        let detail = item.subtitle.isEmpty ? item.calendarName : item.subtitle

        return HStack(alignment: .top, spacing: 8) {
            Text(startText)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: agendaTimeColumnWidth, alignment: .trailing)
                .padding(.top, 6)
                .opacity(isPast ? 0.5 : 1)

            timelineNodeColumn(isFirst: isFirst, isLast: isLast, topInset: 7) {
                Circle()
                    .fill(item.color)
                    .frame(width: 10, height: 10)
                    .opacity(isPast ? 0.5 : 1)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text("\(range) · \(detail)")
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let url = item.videoMeetingURL, !isPast {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label(l10n.t("加入会议", "Join"), systemImage: "video.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .roundedDropdownButton(.prominent, cornerRadius: 6, horizontalPadding: 7, verticalPadding: 3)
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 6)
            .opacity(isPast ? 0.5 : 1)

            Spacer(minLength: 0)

            if let muteKey = item.menuBarMuteKey, !isPast {
                menuBarMuteControl(
                    muteKey: muteKey,
                    isHovered: hoveredEventID == item.id
                )
                .padding(.top, 5)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .agendaRowSurface(verticalPadding: 0, tint: item.color)
        .onHover { hovering in
            if hovering {
                hoveredEventID = item.id
            } else if hoveredEventID == item.id {
                hoveredEventID = nil
            }
        }
        .help(item.calendarName)
        .onTapGesture {
            eventKit.openSystemCalendarApp()
        }
    }

    /// Trailing control of an event row. On hover it offers "不再提示": this one occurrence then gets
    /// no menu bar dot or countdown (other events are unaffected). A muted event keeps a small
    /// bell-slash mark, and hovering it offers to turn the hint back on.
    @ViewBuilder
    private func menuBarMuteControl(muteKey: String, isHovered: Bool) -> some View {
        let isMuted = settings.mutedMenuBarEventKeys.contains(muteKey)
        if isHovered {
            Button {
                if isMuted {
                    settings.mutedMenuBarEventKeys.remove(muteKey)
                } else {
                    settings.mutedMenuBarEventKeys.insert(muteKey)
                }
            } label: {
                Label(
                    isMuted ? l10n.t("恢复提示", "Remind") : l10n.t("不再提示", "Don't Remind"),
                    systemImage: isMuted ? "bell" : "bell.slash"
                )
                .font(.system(size: 10.5, weight: .medium))
            }
            .roundedDropdownButton(.secondary, cornerRadius: 6, horizontalPadding: 7, verticalPadding: 3)
            .help(isMuted
                ? l10n.t("重新在菜单栏显示这个日程的圆点和倒计时", "Show this event's dot and countdown in the menu bar again")
                : l10n.t("这个日程不再在菜单栏显示圆点和倒计时，其他日程不受影响", "Hide this event's dot and countdown in the menu bar; other events are unaffected"))
        } else if isMuted {
            Image(systemName: "bell.slash")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .padding(.top, 3)
                .accessibilityLabel(l10n.t("不在菜单栏提示", "Muted in menu bar"))
        }
    }

    private func timelineTaskRow(
        _ item: AgendaItem,
        day: SimpleDate,
        displayTZ: TimeZone,
        isFirst: Bool,
        isLast: Bool,
        showsDueDate: Bool = false
    ) -> some View {
        // All-day reminders only count as overdue once their day has passed.
        let overdue = item.isOverdue && (!item.isAllDay || day < todayInZone)
        let timeLabel: String = {
            // In the overdue group under today, the due date says more than the time.
            if showsDueDate {
                return settings.isChineseUI ? "\(day.month)月\(day.day)日" : "\(day.month)/\(day.day)"
            }
            if item.isAllDay || item.startDate == nil {
                return overdue ? l10n.t("逾期", "Overdue") : l10n.t("随时", "Anytime")
            }
            return agendaClockText(item.startDate!, in: displayTZ)
        }()
        let meta = overdue ? "\(item.calendarName) · \(l10n.t("已逾期", "Overdue"))" : item.calendarName

        return HStack(alignment: .top, spacing: 8) {
            Text(timeLabel)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(overdue ? Color.red : (item.isAllDay ? Color.secondary : Color.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: agendaTimeColumnWidth, alignment: .trailing)
                .padding(.top, 6)

            timelineNodeColumn(isFirst: isFirst, isLast: isLast, topInset: 3.5) {
                Button {
                    HapticFeedback.tick()
                    Task {
                        await eventKit.toggleReminderCompletion(itemID: item.id)
                        onPreferredSizeChanged?()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(item.color, lineWidth: 1.5)
                            .frame(width: 13, height: 13)
                        if item.isCompleted {
                            Circle()
                                .fill(item.color)
                                .frame(width: 7, height: 7)
                        }
                    }
                    .frame(width: 17, height: 17)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(item.isCompleted ? l10n.t("标记为未完成", "Mark as Incomplete") : l10n.t("标记为完成", "Mark as Completed"))
            }

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 4) {
                    if let marks = priorityMarks(item.priority), !item.isCompleted {
                        Text(marks)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.red)
                    }
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .strikethrough(item.isCompleted, color: .secondary)
                        .foregroundStyle(item.isCompleted ? HierarchicalShapeStyle.tertiary : HierarchicalShapeStyle.primary)
                        .lineLimit(1)
                }
                Text(meta)
                    .font(.system(size: 10.5, weight: overdue ? .medium : .regular))
                    .foregroundStyle(overdue ? Color.red : Color.secondary)
                    .lineLimit(1)
            }
            .padding(.vertical, 6)

            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .agendaRowSurface(verticalPadding: 0, tint: item.color)
        .onTapGesture {
            eventKit.openSystemRemindersApp()
        }
    }

    private func timelineNowRow(displayTZ: TimeZone, isFirst: Bool, isLast: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(agendaClockText(clock.minuteNow, in: displayTZ))
                .font(.system(size: 10, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.red)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: agendaTimeColumnWidth, alignment: .trailing)

            VStack(spacing: 0) {
                timelineRailSegment
                    .frame(maxHeight: .infinity)
                    .opacity(isFirst ? 0 : 1)
                Circle()
                    .fill(Color.red)
                    .frame(width: 9, height: 9)
                timelineRailSegment
                    .frame(maxHeight: .infinity)
                    .opacity(isLast ? 0 : 1)
            }
            .frame(width: timelineNodeWidth)

            Rectangle()
                .fill(Color.red)
                .frame(height: 1.5)
                .padding(.leading, -8)
        }
        .padding(.horizontal, 8)
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(l10n.t("现在", "Now"))
    }

    private func allDayStrip(_ items: [AgendaItem]) -> some View {
        HStack(spacing: 8) {
            Text(l10n.allDay)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.tertiary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(items) { item in
                        Button {
                            eventKit.openSystemCalendarApp()
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 7, height: 7)
                                Text(item.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(item.color.opacity(0.14))
                            )
                        }
                        .buttonStyle(.plain)
                        .help(item.calendarName)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    // MARK: Agenda helpers

    /// Matches the Reminders app: high = !!!, medium = !!, low = !
    private func priorityMarks(_ priority: Int) -> String? {
        switch priority {
        case 1...4: return "!!!"
        case 5: return "!!"
        case 6...9: return "!"
        default: return nil
        }
    }

    private func agendaClockText(_ date: Date, in tz: TimeZone) -> String {
        MenuBarFormatter.timeString(
            for: date,
            in: tz,
            use24Hour: settings.use24Hour,
            showAmPm: settings.showAmPm,
            showSeconds: false,
            isChinese: settings.isChineseUI
        )
    }

    private var permissionOnboardingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("连接 macOS 日历与提醒事项", "Connect macOS Calendar & Reminders"))
                .font(.system(size: 12, weight: .semibold))
            Text(l10n.t(
                "本地原生 EventKit 读取，按所选时区自动换算日程并支持直接勾选完成提醒。",
                "Local native EventKit sync. Automatically converts event times to the selected timezone."
            ))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    Task {
                        _ = await eventKit.requestCalendarAccess()
                        onPreferredSizeChanged?()
                    }
                } label: {
                    Label(l10n.t("连接日历", "Calendar"), systemImage: "calendar")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .roundedDropdownButton(.prominent, cornerRadius: 8, horizontalPadding: 10, verticalPadding: 5.5)

                Button {
                    Task {
                        _ = await eventKit.requestRemindersAccess()
                        onPreferredSizeChanged?()
                    }
                } label: {
                    Label(l10n.t("连接提醒事项", "Reminders"), systemImage: "checklist")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .roundedDropdownButton(.secondary, cornerRadius: 8, horizontalPadding: 10, verticalPadding: 5.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .liquidGlassCard(cornerRadius: 11)
    }

    // MARK: - Actions

    private func stepMonth(_ delta: Int) {
        var m = displayedMonth + delta
        var y = displayedYear
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        displayedYear = y
        displayedMonth = m
        selectedDate = SimpleDate(year: y, month: m, day: 1)
    }

    private func jumpToToday() {
        let t = todayInZone
        displayedYear = t.year
        displayedMonth = t.month
        selectedDate = t
    }

    /// The ISO 8601 week of a row: the week that holds the row's Thursday. Taking the row's first day
    /// was a week behind whenever weeks start on Sunday, as Sunday closes the previous ISO week.
    private func weekNumber(forRow row: [SimpleDate]) -> Int {
        let utc = TimeZone(secondsFromGMT: 0)!
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = utc
        let thursday = row.first { cal.component(.weekday, from: $0.noonDate(in: utc)) == 5 } ?? row[min(3, row.count - 1)]
        return cal.component(.weekOfYear, from: thursday.noonDate(in: utc))
    }
}
