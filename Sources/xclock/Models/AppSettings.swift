import Foundation
import Observation
import ServiceManagement

enum PrefixStyle: String, CaseIterable, Identifiable, Codable {
    case none
    case short
    case pill

    var id: Self { self }
}

enum UILanguage: String, CaseIterable, Identifiable, Codable {
    case system
    case zhHans
    case en

    var id: Self { self }

    var resolvedIsChinese: Bool {
        switch self {
        case .zhHans:
            return true
        case .en:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "zh-Hans"
            return preferred.lowercased().hasPrefix("zh")
        }
    }

    var locale: Locale {
        resolvedIsChinese ? Locale(identifier: "zh_Hans_CN") : Locale(identifier: "en_US")
    }
}

enum MenuBarLocaleMode: String, CaseIterable, Identifiable, Codable {
    case followUI
    case chinese
    case english

    var id: Self { self }
}

enum StatutoryHolidayScope: String, CaseIterable, Identifiable, Codable {
    case chinaOnly
    case allTimezones

    var id: Self { self }
}

enum WeekStartDay: Int, CaseIterable, Identifiable, Codable {
    case monday = 2
    case sunday = 1

    var id: Self { self }
}

enum CopyTimeFormat: String, CaseIterable, Identifiable, Codable {
    case menuBar
    case full
    case iso8601

    var id: Self { self }
}

/// The app icon the user picked in Settings > General. `idea` is the icon the bundle ships with.
enum AppIconStyle: String, CaseIterable, Identifiable, Codable {
    case idea
    case minimal

    var id: Self { self }

    /// The `.icns` file in the app's resources.
    var resourceName: String {
        switch self {
        case .idea: return "AppIcon"
        case .minimal: return "AppIcon-Minimal"
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // MARK: - Timezones
    var favorites: [FavoriteTimezone] {
        didSet { saveCodable(favorites, forKey: Keys.favorites) }
    }

    var activeTimezoneID: String {
        didSet { defaults.set(activeTimezoneID, forKey: Keys.activeTimezoneID) }
    }

    // MARK: - Menu Bar Style
    var showMonthDay: Bool {
        didSet { defaults.set(showMonthDay, forKey: Keys.showMonthDay) }
    }

    var showWeekday: Bool {
        didSet { defaults.set(showWeekday, forKey: Keys.showWeekday) }
    }

    var use24Hour: Bool {
        didSet { defaults.set(use24Hour, forKey: Keys.use24Hour) }
    }

    var showAmPm: Bool {
        didSet { defaults.set(showAmPm, forKey: Keys.showAmPm) }
    }

    /// Show seconds in menu bar (off by default to keep timer minute-aligned and calm).
    var showSeconds: Bool {
        didSet { defaults.set(showSeconds, forKey: Keys.showSeconds) }
    }

    var flashColon: Bool {
        didSet { defaults.set(flashColon, forKey: Keys.flashColon) }
    }

    var prefixStyle: PrefixStyle {
        didSet { defaults.set(prefixStyle.rawValue, forKey: Keys.prefixStyle) }
    }

    var menuBarLocale: MenuBarLocaleMode {
        didSet { defaults.set(menuBarLocale.rawValue, forKey: Keys.menuBarLocale) }
    }

    // MARK: - Calendar & Holidays
    /// Independent global Lunar toggle — applies to ALL timezones when checked.
    var showLunarCalendar: Bool {
        didSet { defaults.set(showLunarCalendar, forKey: Keys.showLunarCalendar) }
    }

    var showSolarTerms: Bool {
        didSet { defaults.set(showSolarTerms, forKey: Keys.showSolarTerms) }
    }

    var showStatutoryHolidays: Bool {
        didSet { defaults.set(showStatutoryHolidays, forKey: Keys.showStatutoryHolidays) }
    }

    var statutoryHolidayScope: StatutoryHolidayScope {
        didSet { defaults.set(statutoryHolidayScope.rawValue, forKey: Keys.statutoryHolidayScope) }
    }

    var showHolidayCountdown: Bool {
        didSet { defaults.set(showHolidayCountdown, forKey: Keys.showHolidayCountdown) }
    }

    /// Menu bar: a colored dot after the time when today still has events or unfinished reminders.
    var menuBarAgendaDot: Bool {
        didSet { defaults.set(menuBarAgendaDot, forKey: Keys.menuBarAgendaDot) }
    }

    /// Menu bar: the event's name and a countdown shortly before it starts.
    var menuBarUpcomingEvent: Bool {
        didSet { defaults.set(menuBarUpcomingEvent, forKey: Keys.menuBarUpcomingEvent) }
    }

    /// Single event occurrences the user muted from the panel ("不再提示"): they get no menu bar dot
    /// or countdown. Keys are `AgendaItem.menuBarMuteKey`; old ones are pruned automatically.
    var mutedMenuBarEventKeys: Set<String> {
        didSet { defaults.set(Array(mutedMenuBarEventKeys), forKey: Keys.mutedMenuBarEventKeys) }
    }

    /// ICS calendar the public holiday and make-up workday data is subscribed from.
    /// Empty means no subscription: only the data bundled with the app is used.
    static let defaultHolidayICSURL = "https://raw.githubusercontent.com/lanceliao/china-holiday-calender/master/holidayCal.ics"

    var holidayICSURL: String {
        didSet { defaults.set(holidayICSURL, forKey: Keys.holidayICSURL) }
    }

    var weekStart: WeekStartDay {
        didSet { defaults.set(weekStart.rawValue, forKey: Keys.weekStart) }
    }

    var showWeekNumbers: Bool {
        didSet { defaults.set(showWeekNumbers, forKey: Keys.showWeekNumbers) }
    }

    // MARK: - EventKit (Calendar & Reminders)
    var calendarIntegrationEnabled: Bool {
        didSet { defaults.set(calendarIntegrationEnabled, forKey: Keys.calendarIntegrationEnabled) }
    }

    var remindersIntegrationEnabled: Bool {
        didSet { defaults.set(remindersIntegrationEnabled, forKey: Keys.remindersIntegrationEnabled) }
    }

    var disabledCalendarIDs: Set<String> {
        didSet { defaults.set(Array(disabledCalendarIDs), forKey: Keys.disabledCalendarIDs) }
    }

    var disabledReminderListIDs: Set<String> {
        didSet { defaults.set(Array(disabledReminderListIDs), forKey: Keys.disabledReminderListIDs) }
    }

    var showCalendarDots: Bool {
        didSet { defaults.set(showCalendarDots, forKey: Keys.showCalendarDots) }
    }

    var convertEventsToActiveTimezone: Bool {
        didSet { defaults.set(convertEventsToActiveTimezone, forKey: Keys.convertEventsToActiveTimezone) }
    }

    var showCompletedReminders: Bool {
        didSet { defaults.set(showCompletedReminders, forKey: Keys.showCompletedReminders) }
    }

    /// The All / Events / Tasks picker above the calendar panel's agenda. Off by default.
    var showAgendaFilter: Bool {
        didSet { defaults.set(showAgendaFilter, forKey: Keys.showAgendaFilter) }
    }

    /// How many days the calendar panel's agenda can list, starting at the selected day.
    static let agendaDayCountRange = 1...14
    static let defaultAgendaDayCount = 7

    static func clampedAgendaDayCount(_ value: Int) -> Int {
        min(max(value, agendaDayCountRange.lowerBound), agendaDayCountRange.upperBound)
    }

    /// How many days the agenda lists, starting at the selected day. 7 by default, 1–14.
    var agendaDayCount: Int {
        didSet {
            let clamped = Self.clampedAgendaDayCount(agendaDayCount)
            if clamped != agendaDayCount { agendaDayCount = clamped; return }
            defaults.set(agendaDayCount, forKey: Keys.agendaDayCount)
        }
    }

    // MARK: - General
    var uiLanguage: UILanguage {
        didSet { defaults.set(uiLanguage.rawValue, forKey: Keys.uiLanguage) }
    }

    var swapMouseButtons: Bool {
        didSet { defaults.set(swapMouseButtons, forKey: Keys.swapMouseButtons) }
    }

    var copyFormat: CopyTimeFormat {
        didSet { defaults.set(copyFormat.rawValue, forKey: Keys.copyFormat) }
    }

    var appIconStyle: AppIconStyle {
        didSet {
            guard appIconStyle != oldValue else { return }
            defaults.set(appIconStyle.rawValue, forKey: Keys.appIconStyle)
            AppIconManager.apply(appIconStyle)
        }
    }

    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            updateLaunchAtLogin(enabled: launchAtLogin)
        }
    }

    // MARK: - Derived Properties

    var activeTimezone: FavoriteTimezone {
        favorites.first(where: { $0.id == activeTimezoneID })
            ?? favorites.first
            ?? TimezoneCatalog.defaultFavorites[0]
    }

    var isChineseUI: Bool {
        uiLanguage.resolvedIsChinese
    }

    var isChineseMenuBar: Bool {
        switch menuBarLocale {
        case .followUI: return isChineseUI
        case .chinese: return true
        case .english: return false
        }
    }

    var shouldShowStatutoryForActiveTimezone: Bool {
        guard showStatutoryHolidays else { return false }
        switch statutoryHolidayScope {
        case .chinaOnly: return activeTimezone.isChinaMainland
        case .allTimezones: return true
        }
    }

    // MARK: - Init

    private init() {
        let loadedFavs: [FavoriteTimezone] = Self.loadCodable(from: UserDefaults.standard, key: Keys.favorites)
            ?? TimezoneCatalog.defaultFavorites
        let initialFavs = loadedFavs.isEmpty ? TimezoneCatalog.defaultFavorites : loadedFavs
        self.favorites = initialFavs

        let defaultTZ = TimeZone.current.identifier
        let initialActive: String
        if let savedID = defaults.string(forKey: Keys.activeTimezoneID),
           initialFavs.contains(where: { $0.id == savedID }) {
            initialActive = savedID
        } else if initialFavs.contains(where: { $0.id == defaultTZ }) {
            initialActive = defaultTZ
        } else {
            initialActive = initialFavs[0].id
        }
        self.activeTimezoneID = initialActive

        self.showMonthDay = defaults.object(forKey: Keys.showMonthDay) as? Bool ?? true
        self.showWeekday = defaults.object(forKey: Keys.showWeekday) as? Bool ?? true
        self.use24Hour = defaults.object(forKey: Keys.use24Hour) as? Bool ?? true
        self.showAmPm = defaults.object(forKey: Keys.showAmPm) as? Bool ?? true
        self.showSeconds = defaults.object(forKey: Keys.showSeconds) as? Bool ?? false
        self.flashColon = defaults.object(forKey: Keys.flashColon) as? Bool ?? false
        self.prefixStyle = PrefixStyle(rawValue: defaults.string(forKey: Keys.prefixStyle) ?? "") ?? .short
        self.menuBarLocale = MenuBarLocaleMode(rawValue: defaults.string(forKey: Keys.menuBarLocale) ?? "") ?? .followUI

        self.showLunarCalendar = defaults.object(forKey: Keys.showLunarCalendar) as? Bool ?? true
        self.showSolarTerms = defaults.object(forKey: Keys.showSolarTerms) as? Bool ?? true
        self.showStatutoryHolidays = defaults.object(forKey: Keys.showStatutoryHolidays) as? Bool ?? true
        self.statutoryHolidayScope = StatutoryHolidayScope(rawValue: defaults.string(forKey: Keys.statutoryHolidayScope) ?? "") ?? .chinaOnly
        self.showHolidayCountdown = defaults.object(forKey: Keys.showHolidayCountdown) as? Bool ?? true
        self.menuBarAgendaDot = defaults.object(forKey: Keys.menuBarAgendaDot) as? Bool ?? true
        self.menuBarUpcomingEvent = defaults.object(forKey: Keys.menuBarUpcomingEvent) as? Bool ?? true
        self.mutedMenuBarEventKeys = Set(defaults.stringArray(forKey: Keys.mutedMenuBarEventKeys) ?? [])
        self.holidayICSURL = defaults.string(forKey: Keys.holidayICSURL) ?? Self.defaultHolidayICSURL
        self.weekStart = WeekStartDay(rawValue: defaults.object(forKey: Keys.weekStart) as? Int ?? WeekStartDay.monday.rawValue) ?? .monday
        self.showWeekNumbers = defaults.object(forKey: Keys.showWeekNumbers) as? Bool ?? false

        self.calendarIntegrationEnabled = defaults.object(forKey: Keys.calendarIntegrationEnabled) as? Bool ?? true
        self.remindersIntegrationEnabled = defaults.object(forKey: Keys.remindersIntegrationEnabled) as? Bool ?? true
        self.disabledCalendarIDs = Set(defaults.stringArray(forKey: Keys.disabledCalendarIDs) ?? [])
        self.disabledReminderListIDs = Set(defaults.stringArray(forKey: Keys.disabledReminderListIDs) ?? [])
        self.showCalendarDots = defaults.object(forKey: Keys.showCalendarDots) as? Bool ?? true
        self.convertEventsToActiveTimezone = defaults.object(forKey: Keys.convertEventsToActiveTimezone) as? Bool ?? true
        self.showCompletedReminders = defaults.object(forKey: Keys.showCompletedReminders) as? Bool ?? false
        self.showAgendaFilter = defaults.object(forKey: Keys.showAgendaFilter) as? Bool ?? false
        self.agendaDayCount = Self.clampedAgendaDayCount(defaults.object(forKey: Keys.agendaDayCount) as? Int ?? Self.defaultAgendaDayCount)

        self.uiLanguage = UILanguage(rawValue: defaults.string(forKey: Keys.uiLanguage) ?? "") ?? .system
        self.swapMouseButtons = defaults.object(forKey: Keys.swapMouseButtons) as? Bool ?? false
        self.copyFormat = CopyTimeFormat(rawValue: defaults.string(forKey: Keys.copyFormat) ?? "") ?? .menuBar
        self.appIconStyle = AppIconStyle(rawValue: defaults.string(forKey: Keys.appIconStyle) ?? "") ?? .idea
        self.launchAtLogin = Self.isLaunchAtLoginRegistered(SMAppService.mainApp.status)
    }

    // MARK: - Favorite Timezone Mutations

    func addFavorite(_ item: FavoriteTimezone) {
        guard !favorites.contains(where: { $0.id == item.id }) else { return }
        favorites.append(item)
    }

    func removeFavorite(id: String) {
        guard favorites.count > 1 else { return }
        favorites.removeAll(where: { $0.id == id })
        if activeTimezoneID == id, let first = favorites.first {
            activeTimezoneID = first.id
        }
    }

    func moveFavoriteUp(id: String) {
        guard let idx = favorites.firstIndex(where: { $0.id == id }), idx > 0 else { return }
        favorites.swapAt(idx, idx - 1)
    }

    func moveFavoriteDown(id: String) {
        guard let idx = favorites.firstIndex(where: { $0.id == id }), idx < favorites.count - 1 else { return }
        favorites.swapAt(idx, idx + 1)
    }

    static let maxAliasLength = 10

    func updateAlias(for id: String, alias: String) {
        guard let idx = favorites.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = String(alias.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxAliasLength))
        if !cleaned.isEmpty, favorites[idx].alias != cleaned {
            favorites[idx].alias = cleaned
        }
    }

    // MARK: - Launch at Login

    private func updateLaunchAtLogin(enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            // Fails when running unsigned or via `swift run`; the switch then shows the real state below.
        }
        if service.status == .requiresApproval {
            // Registered, but macOS wants the user to allow it in Login Items first.
            SMAppService.openSystemSettingsLoginItems()
        }
        // Show what macOS actually has, not what was asked for. (Setting the property inside its own
        // didSet does not call didSet again.)
        launchAtLogin = Self.isLaunchAtLoginRegistered(service.status)
    }

    private static func isLaunchAtLoginRegistered(_ status: SMAppService.Status) -> Bool {
        status == .enabled || status == .requiresApproval
    }

    // MARK: - Persistence Helpers

    private func saveCodable<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCodable<T: Decodable>(from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private enum Keys {
        static let favorites = "xclock.favorites"
        static let activeTimezoneID = "xclock.activeTimezoneID"
        static let showMonthDay = "xclock.showMonthDay"
        static let showWeekday = "xclock.showWeekday"
        static let use24Hour = "xclock.use24Hour"
        static let showAmPm = "xclock.showAmPm"
        static let showSeconds = "xclock.showSeconds"
        static let flashColon = "xclock.flashColon"
        static let prefixStyle = "xclock.prefixStyle"
        static let menuBarLocale = "xclock.menuBarLocale"
        static let showLunarCalendar = "xclock.showLunarCalendar"
        static let showSolarTerms = "xclock.showSolarTerms"
        static let showStatutoryHolidays = "xclock.showStatutoryHolidays"
        static let statutoryHolidayScope = "xclock.statutoryHolidayScope"
        static let showHolidayCountdown = "xclock.showHolidayCountdown"
        static let holidayICSURL = "xclock.holidayICSURL"
        static let menuBarAgendaDot = "xclock.menuBarAgendaDot"
        static let menuBarUpcomingEvent = "xclock.menuBarUpcomingEvent"
        static let mutedMenuBarEventKeys = "xclock.mutedMenuBarEventKeys"
        static let weekStart = "xclock.weekStart"
        static let showWeekNumbers = "xclock.showWeekNumbers"
        static let calendarIntegrationEnabled = "xclock.calendarIntegrationEnabled"
        static let remindersIntegrationEnabled = "xclock.remindersIntegrationEnabled"
        static let disabledCalendarIDs = "xclock.disabledCalendarIDs"
        static let disabledReminderListIDs = "xclock.disabledReminderListIDs"
        static let showCalendarDots = "xclock.showCalendarDots"
        static let convertEventsToActiveTimezone = "xclock.convertEventsToActiveTimezone"
        static let showCompletedReminders = "xclock.showCompletedReminders"
        static let showAgendaFilter = "xclock.showAgendaFilter"
        static let agendaDayCount = "xclock.agendaDayCount"
        static let uiLanguage = "xclock.uiLanguage"
        static let swapMouseButtons = "xclock.swapMouseButtons"
        static let copyFormat = "xclock.copyFormat"
        static let appIconStyle = "xclock.appIconStyle"
    }
}
