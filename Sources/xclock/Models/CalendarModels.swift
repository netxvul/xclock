import AppKit
import Foundation
import SwiftUI

/// Timezone-independent calendar date (YYYY-MM-DD) for grid rendering & holiday lookup.
struct SimpleDate: Hashable, Comparable, Identifiable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    var id: String { isoKey }

    var isoKey: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (lhs: SimpleDate, rhs: SimpleDate) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }

    static func from(date: Date, in timeZone: TimeZone) -> SimpleDate {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return SimpleDate(year: c.year ?? 2026, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Midday Date in the requested timezone (safe from DST midnight shifts).
    func noonDate(in timeZone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12, minute: 0)) ?? Date()
    }

    /// 1 = Sunday ... 7 = Saturday
    var weekday: Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let dt = cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
        return cal.component(.weekday, from: dt)
    }

    var isWeekend: Bool {
        weekday == 1 || weekday == 7
    }

    func addingDays(_ offset: Int) -> SimpleDate {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let dt = cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
        let next = cal.date(byAdding: .day, value: offset, to: dt) ?? dt
        let c = cal.dateComponents([.year, .month, .day], from: next)
        return SimpleDate(year: c.year ?? year, month: c.month ?? month, day: c.day ?? day)
    }

    func daysUntil(_ other: SimpleDate) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let d1 = cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
        let d2 = cal.date(from: DateComponents(year: other.year, month: other.month, day: other.day, hour: 12)) ?? Date()
        return cal.dateComponents([.day], from: d1, to: d2).day ?? 0
    }
}

struct LunarInfo: Hashable, Sendable {
    let ganZhiYear: String     // e.g. "丙午年"
    let zodiac: String         // e.g. "马年"
    let monthName: String      // e.g. "十月", "冬月", "腊月", "闰六月"
    let dayName: String        // e.g. "初一", "廿七"
    let isFirstDayOfMonth: Bool
    let isLeapMonth: Bool
    let traditionalFestival: String? // e.g. "春节", "中秋节", "除夕"
    let solarTerm: String?           // e.g. "大雪", "冬至"
}

enum HolidayDayKind: Sendable {
    case offDay      // 法定休假（休）
    case workday     // 调休补班（班）
}

struct HolidayEntry: Codable, Hashable, Sendable {
    let name: String
    let date: String // YYYY-MM-DD
    let isOffDay: Bool

    var kind: HolidayDayKind {
        isOffDay ? .offDay : .workday
    }
}

struct UpcomingHolidayInfo: Sendable {
    let name: String
    let startDate: SimpleDate
    let daysRemaining: Int
}

enum AgendaItemKind: Hashable {
    case event
    case reminder
}

struct AgendaItem: Identifiable, Hashable {
    let id: String
    let kind: AgendaItemKind
    let title: String
    let subtitle: String
    let calendarID: String
    let calendarName: String
    let colorHex: String
    let startDate: Date?
    let endDate: Date?
    let isAllDay: Bool
    let isCompleted: Bool
    let isOverdue: Bool
    let priority: Int
    let videoMeetingURL: URL?
    let dayKey: SimpleDate

    var color: Color {
        Color(hex: colorHex) ?? .accentColor
    }

    /// Identifies this one occurrence of a timed event for the menu bar mute list
    /// ("<eventIdentifier>-<start epoch seconds>"); nil for reminders and all-day events.
    var menuBarMuteKey: String? {
        guard kind == .event, !isAllDay, id.hasPrefix("ev-") else { return nil }
        return String(id.dropFirst(3))
    }

    static func menuBarMuteKey(eventIdentifier: String?, start: Date) -> String {
        "\(eventIdentifier ?? "")-\(Int(start.timeIntervalSince1970))"
    }
}

struct CalendarSourceInfo: Identifiable, Hashable {
    let id: String
    let title: String
    let accountName: String
    let colorHex: String
    let isReminderList: Bool

    var color: Color {
        Color(hex: colorHex) ?? .accentColor
    }
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

extension CGColor {
    var hexString: String {
        guard let srgb = converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let comps = srgb.components, comps.count >= 3 else {
            return "#007AFF"
        }
        let r = Int(round(max(0, min(1, comps[0])) * 255))
        let g = Int(round(max(0, min(1, comps[1])) * 255))
        let b = Int(round(max(0, min(1, comps[2])) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
