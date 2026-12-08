import AppKit
import Foundation
import XCTest
@testable import xclock

final class XClockTests: XCTestCase {
    func testLunarDatesAndFestivals() {
        let dec5 = LunarCalendarService.lunarInfo(for: SimpleDate(year: 2026, month: 12, day: 5))
        XCTAssertEqual(dec5.ganZhiYear, "丙午年")
        XCTAssertEqual(dec5.zodiac, "马年")
        XCTAssertEqual(dec5.monthName, "十月")
        XCTAssertEqual(dec5.dayName, "廿七")
        XCTAssertFalse(dec5.isFirstDayOfMonth)

        let dec9 = LunarCalendarService.lunarInfo(for: SimpleDate(year: 2026, month: 12, day: 9))
        XCTAssertEqual(dec9.monthName, "冬月")
        XCTAssertEqual(dec9.dayName, "初一")
        XCTAssertTrue(dec9.isFirstDayOfMonth)

        let chuxi = LunarCalendarService.lunarInfo(for: SimpleDate(year: 2027, month: 2, day: 5))
        XCTAssertEqual(chuxi.traditionalFestival, "除夕")

        let springFestival = LunarCalendarService.lunarInfo(for: SimpleDate(year: 2027, month: 2, day: 6))
        XCTAssertEqual(springFestival.traditionalFestival, "春节")

        let lantern = LunarCalendarService.lunarInfo(for: SimpleDate(year: 2027, month: 2, day: 20))
        XCTAssertEqual(lantern.traditionalFestival, "元宵节")
    }

    func testTwentyFourSolarTermsAccuracy() {
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2026, month: 12, day: 7)), "大雪")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2026, month: 12, day: 22)), "冬至")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2027, month: 1, day: 5)), "小寒")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2027, month: 1, day: 20)), "大寒")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2027, month: 2, day: 4)), "立春")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2027, month: 2, day: 19)), "雨水")
        // Terms that fall just after midnight Beijing time, where the formula alone was a day early.
        // Dates from the Hong Kong Observatory table bundled as solar_terms.json.
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2014, month: 3, day: 6)), "惊蛰")
        XCTAssertNil(LunarCalendarService.solarTerm(for: SimpleDate(year: 2014, month: 3, day: 5)))
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2016, month: 7, day: 7)), "小暑")
        XCTAssertEqual(LunarCalendarService.solarTerm(for: SimpleDate(year: 2051, month: 3, day: 20)), "春分")
        XCTAssertEqual(LunarCalendarService.solarTerms(forYear: 2026).count, 24)
        // Outside 1901–2100 the calculation is still used.
        XCTAssertEqual(LunarCalendarService.solarTerms(forYear: 2150).count, 24)
    }

    @MainActor
    func testChinaHolidaysAndCountdown() {
        let svc = ChinaHolidayService.shared
        let nationalDay = svc.holiday(for: SimpleDate(year: 2026, month: 10, day: 1))
        XCTAssertEqual(nationalDay?.name, "国庆节")
        XCTAssertEqual(nationalDay?.isOffDay, true)

        let adjustedWorkday = svc.holiday(for: SimpleDate(year: 2026, month: 10, day: 10))
        XCTAssertEqual(adjustedWorkday?.isOffDay, false)

        let upcoming = svc.nextUpcomingHoliday(after: SimpleDate(year: 2026, month: 12, day: 5))
        XCTAssertEqual(upcoming?.name, "元旦")
        XCTAssertEqual(upcoming?.daysRemaining, 27)
    }

    func testHolidayICSParsing() {
        let ics = [
            "BEGIN:VCALENDAR",
            "BEGIN:VEVENT",
            "DTSTART;VALUE=DATE:20270101",
            "DTEND;VALUE=DATE:20270102",
            "SUMMARY:元旦 假期 第1天/共3天",
            "END:VEVENT",
            "BEGIN:VEVENT",
            "DTSTART:20231007T090000",
            "DTEND:20231007T180000",
            "SUMMARY:国庆节 补班 第1天/共2天",
            "END:VEVENT",
            "BEGIN:VEVENT",
            "DTSTART;VALUE=DATE:20270206",
            "DTEND;VALUE=DATE:20270209",
            "SUMMARY:春节",
            " （休）",
            "END:VEVENT",
            "BEGIN:VEVENT",
            "DTSTART;VALUE=DATE:20270509",
            "DTEND;VALUE=DATE:20270510",
            "SUMMARY:母亲节",
            "END:VEVENT",
            "END:VCALENDAR",
        ].joined(separator: "\r\n")

        let entries = HolidayICSParser.parse(ics)
        let byDate = Dictionary(uniqueKeysWithValues: entries.map { ($0.date, $0) })
        XCTAssertEqual(byDate["2027-01-01"]?.name, "元旦")
        XCTAssertEqual(byDate["2027-01-01"]?.isOffDay, true)
        XCTAssertEqual(byDate["2023-10-07"]?.name, "国庆节")
        XCTAssertEqual(byDate["2023-10-07"]?.isOffDay, false)
        // Folded SUMMARY line and a three-day all-day event (DTEND is exclusive).
        XCTAssertEqual(byDate["2027-02-06"]?.name, "春节")
        XCTAssertEqual(byDate["2027-02-08"]?.isOffDay, true)
        XCTAssertNil(byDate["2027-02-09"])
        // A festival that is neither a day off nor a workday gets no badge.
        XCTAssertNil(byDate["2027-05-09"])
        XCTAssertEqual(entries.count, 5)

        XCTAssertEqual(
            ChinaHolidayService.normalizedSubscriptionURL("webcal://example.com/a.ics")?.absoluteString,
            "https://example.com/a.ics"
        )
        XCTAssertNil(ChinaHolidayService.normalizedSubscriptionURL("not a url"))
    }

    func testMenuBarAgendaIndicator() {
        let tz = TimeZone(identifier: "Asia/Shanghai")!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        func at(_ h: Int, _ m: Int, day: Int = 5) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
        }
        let meeting = MenuBarAgendaSnapshot.Event(title: "产品周会讨论新版本", start: at(14, 0), end: at(15, 0), colorHex: "#34C759")
        var snapshot = MenuBarAgendaSnapshot(events: [meeting], reminders: [], timeZone: tz)

        // Long before: dot only, in the calendar color.
        var ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(9, 0), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertEqual(ind.dotColorHex, "#34C759")
        XCTAssertNil(ind.upcomingText)

        // 10 minutes before: countdown with the title cut to 8 characters.
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(13, 50), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertEqual(ind.upcomingText, "产品周会讨论新版… 10分钟后")

        // Just started: in progress, then gone after 5 minutes; no dot once nothing is left today.
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(14, 2), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertEqual(ind.upcomingText, "产品周会讨论新版… 进行中")
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(14, 6), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertNil(ind.upcomingText)
        XCTAssertNil(ind.dotColorHex)

        // Both switched off: nothing.
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(13, 50), showDot: false, showUpcoming: false, isChinese: true)
        XCTAssertEqual(ind, MenuBarAgendaIndicator())

        // An overdue reminder turns the dot red.
        snapshot.reminders = [MenuBarAgendaSnapshot.Reminder(
            due: at(10, 0), isAllDay: false, day: SimpleDate(year: 2026, month: 12, day: 5), colorHex: "#FF9500"
        )]
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(11, 0), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertEqual(ind.dotColorHex, MenuBarAgendaIndicator.overdueHex)
        XCTAssertTrue(ind.isOverdue)

        // An all-day reminder due today is pending, not overdue.
        snapshot.events = []
        snapshot.reminders = [MenuBarAgendaSnapshot.Reminder(
            due: at(12, 0), isAllDay: true, day: SimpleDate(year: 2026, month: 12, day: 5), colorHex: "#FF9500"
        )]
        ind = MenuBarAgendaIndicator.make(snapshot: snapshot, now: at(18, 0), showDot: true, showUpcoming: true, isChinese: true)
        XCTAssertEqual(ind.dotColorHex, "#FF9500")
        XCTAssertFalse(ind.isOverdue)
    }

    func testMenuBarDateAndTimeFormatting() {
        let iso = ISO8601DateFormatter()
        let date = iso.date(from: "2026-12-05T11:52:09+08:00")!
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let newYork = TimeZone(identifier: "America/New_York")!

        // Chinese 24h without seconds (default)
        XCTAssertEqual(
            MenuBarFormatter.dateSegmentString(for: date, in: shanghai, showMonthDay: true, showWeekday: true, isChinese: true),
            "12月5日 周六"
        )
        XCTAssertEqual(
            MenuBarFormatter.timeString(for: date, in: shanghai, use24Hour: true, showAmPm: true, showSeconds: false, isChinese: true),
            "11:52"
        )
        // With seconds enabled
        XCTAssertEqual(
            MenuBarFormatter.timeString(for: date, in: shanghai, use24Hour: true, showAmPm: true, showSeconds: true, isChinese: true),
            "11:52:09"
        )
        // English 12h in New York (previous day Friday 22:52 -> 10:52 PM)
        XCTAssertEqual(
            MenuBarFormatter.dateSegmentString(for: date, in: newYork, showMonthDay: true, showWeekday: true, isChinese: false),
            "Fri Dec 4"
        )
        XCTAssertEqual(
            MenuBarFormatter.timeString(for: date, in: newYork, use24Hour: false, showAmPm: true, showSeconds: false, isChinese: false),
            "10:52 PM"
        )
    }

    func testTimezoneCatalogSearch() {
        let sfoMatches = TimezoneCatalog.search("SFO")
        XCTAssertTrue(sfoMatches.contains(where: { $0.id == "America/Los_Angeles" }))

        let zhMatches = TimezoneCatalog.search("新加坡")
        XCTAssertTrue(zhMatches.contains(where: { $0.id == "Asia/Singapore" }))

        let ianaMatches = TimezoneCatalog.search("Pacific/Honolulu")
        XCTAssertTrue(ianaMatches.contains(where: { $0.id == "Pacific/Honolulu" }))

        // Every zone is listed with an empty query, one entry per zone (aliases merged).
        let all = TimezoneCatalog.search("")
        XCTAssertGreaterThan(all.count, 400)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(all.filter { ["Asia/Calcutta", "Asia/Kolkata"].contains($0.id) }.count, 1)
        XCTAssertFalse(all.contains { $0.id == "Asia/Chongqing" }) // same zone as Asia/Shanghai

        // Chinese city and country names from CLDR.
        XCTAssertEqual(TimezoneCatalog.search("里斯本").first?.id, "Europe/Lisbon")
        XCTAssertEqual(TimezoneCatalog.search("里斯本").first?.displayNameZh, "葡萄牙 · 里斯本")
        XCTAssertTrue(TimezoneCatalog.search("巴西").contains { $0.id == "America/Manaus" })
        XCTAssertTrue(TimezoneCatalog.search("胡志明").contains { $0.id == "Asia/Ho_Chi_Minh" || $0.id == "Asia/Saigon" })
        XCTAssertTrue(TimezoneCatalog.search("Asia/Calcutta").contains { $0.id == "Asia/Kolkata" })
        XCTAssertTrue(TimezoneCatalog.search("UTC+5:45").contains { $0.id == "Asia/Kathmandu" || $0.id == "Asia/Katmandu" })
        XCTAssertTrue(TimezoneCatalog.search("太平洋时间").contains { $0.id == "America/Los_Angeles" })
    }

    @MainActor
    func testMenuBarPrefixAdaptsToLightAndDarkAppearances() {
        let settings = AppSettings.shared
        let originalPrefix = settings.prefixStyle
        defer { settings.prefixStyle = originalPrefix }

        settings.prefixStyle = .short
        let title = MenuBarFormatter.attributedMenuBarTitle(for: Date(), settings: settings)
        let prefixColor = title.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        XCTAssertNotNil(prefixColor)

        var lightBrightness: CGFloat = -1
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            lightBrightness = prefixColor?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
        }
        var darkBrightness: CGFloat = -1
        NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
            darkBrightness = prefixColor?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
        }

        XCTAssertLessThan(lightBrightness, 0.1, "Prefix should resolve to dark ink on light menu bar")
        XCTAssertGreaterThan(darkBrightness, 0.9, "Prefix should resolve to light ink on dark menu bar")
    }

    func testShortCityNameFormatting() {
        let sha = FavoriteTimezone(id: "Asia/Shanghai", displayNameZh: "中国 · 上海", displayNameEn: "Shanghai, China", alias: "SHA")
        XCTAssertEqual(sha.shortCityName(isChinese: true), "上海")
        XCTAssertEqual(sha.shortCityName(isChinese: false), "Shanghai")

        let nyc = FavoriteTimezone(id: "America/New_York", displayNameZh: "美国 · 纽约", displayNameEn: "New York, USA", alias: "NYC")
        XCTAssertEqual(nyc.shortCityName(isChinese: true), "纽约")
        XCTAssertEqual(nyc.shortCityName(isChinese: false), "New York")

        let sg = FavoriteTimezone(id: "Asia/Singapore", displayNameZh: "新加坡", displayNameEn: "Singapore", alias: "SIN")
        XCTAssertEqual(sg.shortCityName(isChinese: true), "新加坡")
        XCTAssertEqual(sg.shortCityName(isChinese: false), "Singapore")
    }

    /// Every icon in Settings > General has its .icns in the sources, and the default is the bundle icon
    /// (`CFBundleIconFile` is `AppIcon` in scripts/build-app.sh).
    func testAppIconStylesHaveBundledIcons() {
        XCTAssertEqual(AppIconStyle.idea.resourceName, "AppIcon")
        let iconsDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../Sources/xclock/Resources/AppIcons")
            .standardizedFileURL
        for style in AppIconStyle.allCases {
            let url = iconsDir.appendingPathComponent("\(style.resourceName).icns")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "missing \(url.lastPathComponent)")
            XCTAssertNotNil(NSImage(contentsOf: url), "unreadable \(url.lastPathComponent)")
        }
    }

    // MARK: - ICS edge cases

    /// A fold inside a multi-byte character is invalid UTF-8 until the halves are joined again.
    func testICSDecodeJoinsFoldSplittingMultibyteCharacter() {
        var bytes = Array("BEGIN:VCALENDAR\r\nSUMMARY:春".utf8)
        let jie = Array("节".utf8) // 3 bytes
        bytes += jie[0..<1] + Array("\r\n ".utf8) + jie[1...]
        bytes += Array("\r\nEND:VCALENDAR\r\n".utf8)
        XCTAssertNil(String(bytes: bytes, encoding: .utf8))
        let text = HolidayICSParser.decode(Data(bytes))
        XCTAssertEqual(text?.contains("SUMMARY:春节"), true)
    }

    /// An alarm's SUMMARY inside the event must not replace the event's own; names are case-insensitive.
    func testICSParseSkipsNestedComponentsAndIgnoresCase() {
        let ics = """
        BEGIN:VCALENDAR
        begin:vevent
        BEGIN:VALARM
        SUMMARY:提醒
        END:VALARM
        DTSTART;VALUE=DATE:20270101
        DTEND;VALUE=DATE:20270103
        SUMMARY:元旦 假期
        end:vevent
        END:VCALENDAR
        """
        let entries = HolidayICSParser.parse(ics)
        XCTAssertEqual(entries.map(\.date), ["2027-01-01", "2027-01-02"])
        XCTAssertEqual(entries.first?.name, "元旦")
        XCTAssertEqual(entries.first?.isOffDay, true)
    }

    func testICSUTCTimesUseChinaDayIncludingMinutes() {
        // 15:59 UTC is 23:59 in China, the same day; 16:00 UTC is the next day.
        XCTAssertEqual(HolidayICSParser.day(from: "20271001T155900Z"), SimpleDate(year: 2027, month: 10, day: 1))
        XCTAssertEqual(HolidayICSParser.day(from: "20271001T160000Z"), SimpleDate(year: 2027, month: 10, day: 2))
        XCTAssertEqual(HolidayICSParser.day(from: "20271001T235900"), SimpleDate(year: 2027, month: 10, day: 1))
    }

    func testICSUnescapeIsSinglePass() {
        XCTAssertEqual(HolidayICSParser.unescape(#"a\,b\;c\nd"#), "a,b;c d")
        XCTAssertEqual(HolidayICSParser.unescape(#"C:\\new"#), #"C:\new"#)
    }

    /// A subscription that starts on 2023-12-30 replaces only the dates it spans, not all of 2023.
    func testSubscriptionReplacesOnlyItsDateSpan() {
        let base: [String: HolidayEntry] = [
            "2023-10-01": HolidayEntry(name: "国庆节", date: "2023-10-01", isOffDay: true),
            "2024-02-10": HolidayEntry(name: "旧春节", date: "2024-02-10", isOffDay: true),
            "2026-10-01": HolidayEntry(name: "国庆节", date: "2026-10-01", isOffDay: true)
        ]
        let subscribed = [
            HolidayEntry(name: "元旦", date: "2023-12-30", isOffDay: true),
            HolidayEntry(name: "劳动节", date: "2024-05-01", isOffDay: true)
        ]
        let merged = ChinaHolidayService.merging(subscribed: subscribed, into: base)
        XCTAssertNotNil(merged["2023-10-01"], "dates before the feed are kept")
        XCTAssertNil(merged["2024-02-10"], "dates inside the feed's span come from the feed only")
        XCTAssertNotNil(merged["2026-10-01"], "dates after the feed are kept")
        XCTAssertEqual(merged["2023-12-30"]?.name, "元旦")
    }

    @MainActor
    func testAgendaDayCountDefaultsToSevenAndClampsToOneThroughFourteen() {
        XCTAssertEqual(AppSettings.defaultAgendaDayCount, 7)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(AppSettings.defaultAgendaDayCount), 7)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(0), 1)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(-3), 1)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(1), 1)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(14), 14)
        XCTAssertEqual(AppSettings.clampedAgendaDayCount(30), 14)
    }
}
