import Foundation

/// Offline Chinese Lunar Calendar + 24 Solar Terms.
/// Uses Foundation's `Calendar(identifier: .chinese)` for lunar dates. Solar term dates for 1901–2100
/// come from the Hong Kong Observatory's conversion tables bundled as solar_terms.json
/// (regenerate with scripts/update-solar-terms.py); other years fall back to the Meeus
/// solar longitude calculation, which can be a day off when a term falls near midnight.
enum LunarCalendarService {
    private static let chinaTZ = TimeZone(identifier: "Asia/Shanghai")!

    private static let lunarDays = [
        "", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    private static let lunarMonths = [
        "", "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]

    private static let heavenlyStems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let earthlyBranches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let zodiacAnimals = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]

    /// 24 solar terms ordered by ecliptic longitude 0° (春分) in steps of 15°.
    private static let solarTermNamesByLongitude: [(longitude: Double, name: String)] = [
        (0, "春分"), (15, "清明"), (30, "谷雨"), (45, "立夏"),
        (60, "小满"), (75, "芒种"), (90, "夏至"), (105, "小暑"),
        (120, "大暑"), (135, "立秋"), (150, "处暑"), (165, "白露"),
        (180, "秋分"), (195, "寒露"), (210, "霜降"), (225, "立冬"),
        (240, "小雪"), (255, "大雪"), (270, "冬至"), (285, "小寒"),
        (300, "大寒"), (315, "立春"), (330, "雨水"), (345, "惊蛰")
    ]

    private static var solarTermCache: [Int: [SimpleDate: String]] = [:]
    private static let cacheLock = NSLock()

    static func lunarInfo(for date: SimpleDate, includeSolarTerms: Bool = true) -> LunarInfo {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = chinaTZ
        var chn = Calendar(identifier: .chinese)
        chn.timeZone = chinaTZ

        // Anchor to noon Asia/Shanghai so the Gregorian calendar date maps deterministically
        // regardless of which timezone the user is viewing in the menu bar.
        let dt = greg.date(from: DateComponents(year: date.year, month: date.month, day: date.day, hour: 12, minute: 0)) ?? Date()
        let comps = chn.dateComponents([.year, .month, .day, .isLeapMonth], from: dt)

        let cycleYear = comps.year ?? 1 // 1...60 in sexagenary cycle
        let stemIdx = (cycleYear - 1) % 10
        let branchIdx = (cycleYear - 1) % 12
        let ganZhi = "\(heavenlyStems[stemIdx])\(earthlyBranches[branchIdx])年"
        let zodiac = "\(zodiacAnimals[branchIdx])年"

        let m = comps.month ?? 1
        let d = comps.day ?? 1
        let isLeap = comps.isLeapMonth ?? false
        let rawMonthName = (m >= 1 && m < lunarMonths.count) ? lunarMonths[m] : "\(m)月"
        let monthName = isLeap ? "闰\(rawMonthName)" : rawMonthName
        let dayName = (d >= 1 && d < lunarDays.count) ? lunarDays[d] : "\(d)"

        // Check next day to detect 除夕 (last day of 腊月, whether 29th or 30th).
        let tomorrow = date.addingDays(1)
        let tomorrowDt = greg.date(from: DateComponents(year: tomorrow.year, month: tomorrow.month, day: tomorrow.day, hour: 12, minute: 0)) ?? Date()
        let tomorrowComps = chn.dateComponents([.month, .day, .isLeapMonth], from: tomorrowDt)
        let isChuxi = (tomorrowComps.month == 1 && tomorrowComps.day == 1 && !(tomorrowComps.isLeapMonth ?? false))

        let festival = traditionalFestival(
            gregorian: date,
            lunarMonth: m,
            lunarDay: d,
            isLeapMonth: isLeap,
            isChuxi: isChuxi
        )
        let term = includeSolarTerms ? solarTerm(for: date) : nil

        return LunarInfo(
            ganZhiYear: ganZhi,
            zodiac: zodiac,
            monthName: monthName,
            dayName: dayName,
            isFirstDayOfMonth: d == 1,
            isLeapMonth: isLeap,
            traditionalFestival: festival,
            solarTerm: term
        )
    }

    private static func traditionalFestival(
        gregorian: SimpleDate,
        lunarMonth: Int,
        lunarDay: Int,
        isLeapMonth: Bool,
        isChuxi: Bool
    ) -> String? {
        if isChuxi { return "除夕" }
        if !isLeapMonth {
            switch (lunarMonth, lunarDay) {
            case (1, 1): return "春节"
            case (1, 15): return "元宵节"
            case (2, 2): return "龙抬头"
            case (5, 5): return "端午节"
            case (7, 7): return "七夕"
            case (7, 15): return "中元节"
            case (8, 15): return "中秋节"
            case (9, 9): return "重阳节"
            case (12, 8): return "腊八节"
            case (12, 23): return "小年"
            default: break
            }
        }
        // Major solar public festivals
        switch (gregorian.month, gregorian.day) {
        case (1, 1): return "元旦"
        case (5, 1): return "劳动节"
        case (10, 1): return "国庆节"
        default: return nil
        }
    }

    // MARK: - 24 Solar Terms (Meeus Apparent Solar Longitude)

    static func solarTerm(for date: SimpleDate) -> String? {
        let map = solarTerms(forYear: date.year)
        return map[date]
    }

    static func solarTerms(forYear year: Int) -> [SimpleDate: String] {
        cacheLock.lock()
        if let cached = solarTermCache[year] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let map = bundledSolarTerms(forYear: year) ?? calculatedSolarTerms(forYear: year)

        cacheLock.lock()
        solarTermCache[year] = map
        cacheLock.unlock()
        return map
    }

    // MARK: Bundled Hong Kong Observatory table

    private struct SolarTermTable: Decodable {
        let names: [String]
        let years: [String: [String]] // year → 24 "MMDD" values, in `names` order
    }

    private static let bundledSolarTermTable: SolarTermTable? = {
        let url = Bundle.main.url(forResource: "solar_terms", withExtension: "json")
            ?? Bundle.module.url(forResource: "solar_terms", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SolarTermTable.self, from: data)
    }()

    private static func bundledSolarTerms(forYear year: Int) -> [SimpleDate: String]? {
        guard let table = bundledSolarTermTable,
              let days = table.years[String(year)],
              days.count == table.names.count else { return nil }
        var map: [SimpleDate: String] = [:]
        for (mmdd, name) in zip(days, table.names) {
            guard mmdd.count == 4, let m = Int(mmdd.prefix(2)), let d = Int(mmdd.suffix(2)) else { return nil }
            map[SimpleDate(year: year, month: m, day: d)] = name
        }
        return map
    }

    // MARK: Calculated fallback (outside the bundled years)

    private static func calculatedSolarTerms(forYear year: Int) -> [SimpleDate: String] {
        var map: [SimpleDate: String] = [:]
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = chinaTZ

        // Approximate Julian Day for each solar term in `year`, then refine with Newton-Raphson.
        let jan1JD = julianDay(year: year, month: 1, day: 1.0)
        for (targetLon, name) in solarTermNamesByLongitude {
            // Spring equinox (0°) is ~day 79 of the year; sun moves ~360/365.2422 deg/day.
            var approxDayOfYear = 79.0 + targetLon * (365.2422 / 360.0)
            if approxDayOfYear >= 365.2422 { approxDayOfYear -= 365.2422 }
            var jd = jan1JD + approxDayOfYear

            for _ in 0..<6 {
                let lon = apparentSolarLongitude(jd: jd)
                var diff = targetLon - lon
                if diff > 180 { diff -= 360 }
                if diff < -180 { diff += 360 }
                jd += diff * (365.2422 / 360.0)
                if abs(diff) < 1e-5 { break }
            }

            // Convert UTC JD to Date, then to Asia/Shanghai SimpleDate (standard Chinese almanac rule).
            let unixSeconds = (jd - 2440587.5) * 86400.0
            let termDate = Date(timeIntervalSince1970: unixSeconds)
            let c = greg.dateComponents([.year, .month, .day], from: termDate)
            if c.year == year, let m = c.month, let d = c.day {
                map[SimpleDate(year: year, month: m, day: d)] = name
            }
        }
        return map
    }

    private static func julianDay(year: Int, month: Int, day: Double) -> Double {
        var y = year
        var m = month
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = y / 100
        let b = 2 - a + (a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + day + Double(b) - 1524.5
    }

    /// Apparent solar ecliptic longitude in degrees [0, 360) using Jean Meeus low-precision algorithm (~0.01°).
    private static func apparentSolarLongitude(jd: Double) -> Double {
        let t = (jd - 2451545.0) / 36525.0
        let l0 = normalizeDegrees(280.46646 + 36000.76983 * t + 0.0003032 * t * t)
        let m = normalizeDegrees(357.52911 + 35999.05029 * t - 0.0001537 * t * t)
        let mRad = m * .pi / 180.0
        let c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(mRad)
            + (0.019993 - 0.000101 * t) * sin(2.0 * mRad)
            + 0.000289 * sin(3.0 * mRad)
        let trueLon = l0 + c
        let omega = (125.04 - 1934.136 * t) * .pi / 180.0
        let apparentLon = trueLon - 0.00569 - 0.00478 * sin(omega)
        return normalizeDegrees(apparentLon)
    }

    private static func normalizeDegrees(_ deg: Double) -> Double {
        var r = deg.truncatingRemainder(dividingBy: 360.0)
        if r < 0 { r += 360.0 }
        return r
    }
}
