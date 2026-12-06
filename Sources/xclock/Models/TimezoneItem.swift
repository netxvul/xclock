import Foundation

struct FavoriteTimezone: Codable, Identifiable, Equatable, Hashable {
    let id: String // IANA identifier, e.g. "Asia/Shanghai"
    var displayNameZh: String
    var displayNameEn: String
    var alias: String // Menu bar prefix, e.g. "SHA", "TYO", "NYC"

    var timeZone: TimeZone {
        TimeZone(identifier: id) ?? .current
    }

    func displayName(isChinese: Bool) -> String {
        isChinese ? displayNameZh : displayNameEn
    }

    /// Compact city label used in World Clock rows (e.g., "中国 · 上海" -> "上海", "New York, USA" -> "New York").
    func shortCityName(isChinese: Bool) -> String {
        let full = displayName(isChinese: isChinese).trimmingCharacters(in: .whitespacesAndNewlines)
        if isChinese {
            if let range = full.range(of: " · ", options: .backwards) {
                let tail = String(full[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !tail.isEmpty { return tail }
            }
            return full
        } else {
            if let range = full.range(of: ", ") {
                let head = String(full[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                if !head.isEmpty { return head }
            }
            return full
        }
    }

    var isChinaMainland: Bool {
        TimezoneCatalog.chinaMainlandIdentifiers.contains(id)
    }

    var isGreaterChina: Bool {
        isChinaMainland || TimezoneCatalog.hkMoTwIdentifiers.contains(id)
    }

    func utcOffsetString(at date: Date = Date()) -> String {
        let seconds = timeZone.secondsFromGMT(for: date)
        let sign = seconds >= 0 ? "+" : "-"
        let absSeconds = abs(seconds)
        let hours = absSeconds / 3600
        let minutes = (absSeconds % 3600) / 60
        if minutes == 0 {
            return "UTC\(sign)\(hours)"
        }
        return String(format: "UTC%@%d:%02d", sign, hours, minutes)
    }

    func localHourDifference(at date: Date = Date()) -> Double {
        let targetSec = timeZone.secondsFromGMT(for: date)
        let localSec = TimeZone.current.secondsFromGMT(for: date)
        return Double(targetSec - localSec) / 3600.0
    }
}

enum TimezoneCatalog {
    static let chinaMainlandIdentifiers: Set<String> = [
        "Asia/Shanghai",
        "Asia/Chongqing",
        "Asia/Chungking",
        "Asia/Harbin",
        "Asia/Urumqi",
        "Asia/Kashgar",
        "PRC"
    ]

    static let hkMoTwIdentifiers: Set<String> = [
        "Asia/Hong_Kong",
        "Asia/Macau",
        "Asia/Macao",
        "Asia/Taipei"
    ]

    static let defaultFavorites: [FavoriteTimezone] = [
        FavoriteTimezone(id: "Asia/Shanghai", displayNameZh: "中国 · 上海", displayNameEn: "Shanghai, China", alias: "SHA"),
        FavoriteTimezone(id: "Asia/Tokyo", displayNameZh: "日本 · 东京", displayNameEn: "Tokyo, Japan", alias: "TYO"),
        FavoriteTimezone(id: "America/New_York", displayNameZh: "美国 · 纽约", displayNameEn: "New York, USA", alias: "NYC"),
        FavoriteTimezone(id: "Europe/London", displayNameZh: "英国 · 伦敦", displayNameEn: "London, UK", alias: "LON")
    ]

    static let curated: [FavoriteTimezone] = [
        FavoriteTimezone(id: "Asia/Shanghai", displayNameZh: "中国 · 上海 / 北京", displayNameEn: "Shanghai / Beijing", alias: "SHA"),
        FavoriteTimezone(id: "Asia/Hong_Kong", displayNameZh: "中国香港", displayNameEn: "Hong Kong", alias: "HKG"),
        FavoriteTimezone(id: "Asia/Taipei", displayNameZh: "中国台北", displayNameEn: "Taipei", alias: "TPE"),
        FavoriteTimezone(id: "Asia/Tokyo", displayNameZh: "日本 · 东京", displayNameEn: "Tokyo, Japan", alias: "TYO"),
        FavoriteTimezone(id: "Asia/Seoul", displayNameZh: "韩国 · 首尔", displayNameEn: "Seoul, Korea", alias: "SEL"),
        FavoriteTimezone(id: "Asia/Singapore", displayNameZh: "新加坡", displayNameEn: "Singapore", alias: "SIN"),
        FavoriteTimezone(id: "Asia/Bangkok", displayNameZh: "泰国 · 曼谷", displayNameEn: "Bangkok", alias: "BKK"),
        FavoriteTimezone(id: "Asia/Dubai", displayNameZh: "阿联酋 · 迪拜", displayNameEn: "Dubai, UAE", alias: "DXB"),
        FavoriteTimezone(id: "Asia/Kolkata", displayNameZh: "印度 · 新德里 / 孟买", displayNameEn: "Mumbai / Delhi", alias: "IND"),
        FavoriteTimezone(id: "Australia/Sydney", displayNameZh: "澳大利亚 · 悉尼", displayNameEn: "Sydney", alias: "SYD"),
        FavoriteTimezone(id: "Australia/Melbourne", displayNameZh: "澳大利亚 · 墨尔本", displayNameEn: "Melbourne", alias: "MEL"),
        FavoriteTimezone(id: "Pacific/Auckland", displayNameZh: "新西兰 · 奥克兰", displayNameEn: "Auckland", alias: "AKL"),
        FavoriteTimezone(id: "Europe/London", displayNameZh: "英国 · 伦敦", displayNameEn: "London, UK", alias: "LON"),
        FavoriteTimezone(id: "Europe/Paris", displayNameZh: "法国 · 巴黎", displayNameEn: "Paris, France", alias: "PAR"),
        FavoriteTimezone(id: "Europe/Berlin", displayNameZh: "德国 · 柏林", displayNameEn: "Berlin, Germany", alias: "BER"),
        FavoriteTimezone(id: "Europe/Zurich", displayNameZh: "瑞士 · 苏黎世", displayNameEn: "Zurich", alias: "ZRH"),
        FavoriteTimezone(id: "Europe/Amsterdam", displayNameZh: "荷兰 · 阿姆斯特丹", displayNameEn: "Amsterdam", alias: "AMS"),
        FavoriteTimezone(id: "Europe/Moscow", displayNameZh: "俄罗斯 · 莫斯科", displayNameEn: "Moscow", alias: "MOW"),
        FavoriteTimezone(id: "America/New_York", displayNameZh: "美国 · 纽约", displayNameEn: "New York, USA", alias: "NYC"),
        FavoriteTimezone(id: "America/Los_Angeles", displayNameZh: "美国 · 旧金山 / 洛杉矶", displayNameEn: "San Francisco / LA", alias: "SFO"),
        FavoriteTimezone(id: "America/Chicago", displayNameZh: "美国 · 芝加哥", displayNameEn: "Chicago, USA", alias: "CHI"),
        FavoriteTimezone(id: "America/Denver", displayNameZh: "美国 · 丹佛", displayNameEn: "Denver, USA", alias: "DEN"),
        FavoriteTimezone(id: "America/Toronto", displayNameZh: "加拿大 · 多伦多", displayNameEn: "Toronto", alias: "TOR"),
        FavoriteTimezone(id: "America/Vancouver", displayNameZh: "加拿大 · 温哥华", displayNameEn: "Vancouver", alias: "YVR"),
        FavoriteTimezone(id: "America/Sao_Paulo", displayNameZh: "巴西 · 圣保罗", displayNameEn: "São Paulo", alias: "SAO"),
        FavoriteTimezone(id: "UTC", displayNameZh: "协调世界时 (UTC)", displayNameEn: "Coordinated Universal Time", alias: "UTC")
    ]

    private static let curatedByID: [String: FavoriteTimezone] = Dictionary(
        uniqueKeysWithValues: curated.map { ($0.id, $0) }
    )

    // MARK: - All time zones

    /// One searchable time zone: the item plus the text a query is matched against.
    private struct Entry {
        let item: FavoriteTimezone
        let otherIDs: [String]
        let haystack: String // lowercased names, aliases, country, IANA ids, generic zone names
    }

    /// A row of timezone_names.json: [canonical id, [alias ids], 中文城市, English city, country code].
    private struct NameTable: Decodable {
        let zones: [[NameField]]
        enum NameField: Decodable {
            case text(String), list([String])
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { self = .text(s) } else { self = .list(try c.decode([String].self)) }
            }
            var text: String { if case .text(let s) = self { return s }; return "" }
            var list: [String] { if case .list(let l) = self { return l }; return [] }
        }
    }

    private static let zhLocale = Locale(identifier: "zh_Hans_CN")
    private static let enLocale = Locale(identifier: "en_US")

    /// Every time zone, one entry per zone (aliases such as Asia/Calcutta and Asia/Kolkata are merged).
    /// Names come from Unicode CLDR via the bundled timezone_names.json
    /// (regenerate with scripts/update-timezone-names.py); curated entries keep their hand-written names.
    private static let entries: [Entry] = {
        var result: [Entry] = []
        var seen = Set<String>()

        func add(_ item: FavoriteTimezone, otherIDs: [String], countryCode: String) {
            var parts = [item.displayNameZh, item.displayNameEn, item.alias, item.id] + otherIDs
            if !countryCode.isEmpty {
                parts.append(countryCode)
                parts.append(zhLocale.localizedString(forRegionCode: countryCode) ?? "")
                parts.append(enLocale.localizedString(forRegionCode: countryCode) ?? "")
            }
            if let tz = TimeZone(identifier: item.id) {
                for style in [TimeZone.NameStyle.generic, .standard, .shortStandard] {
                    parts.append(tz.localizedName(for: style, locale: zhLocale) ?? "")
                    parts.append(tz.localizedName(for: style, locale: enLocale) ?? "")
                }
            }
            result.append(Entry(item: item, otherIDs: otherIDs, haystack: parts.joined(separator: "\u{1F}").lowercased()))
            seen.insert(item.id)
            seen.formUnion(otherIDs)
        }

        var table: [(ids: [String], zh: String, en: String, cc: String)] = []
        let url = Bundle.main.url(forResource: "timezone_names", withExtension: "json")
            ?? Bundle.module.url(forResource: "timezone_names", withExtension: "json")
        if let url, let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(NameTable.self, from: data) {
            for row in decoded.zones where row.count >= 5 {
                table.append(([row[0].text] + row[1].list, row[2].text, row[3].text, row[4].text))
            }
        }
        let tableByID: [String: (ids: [String], zh: String, en: String, cc: String)] = {
            var map: [String: (ids: [String], zh: String, en: String, cc: String)] = [:]
            for row in table { for id in row.ids { map[id] = row } }
            return map
        }()

        // 1. Curated zones first, with their aliases merged in.
        for item in curated {
            let row = tableByID[item.id]
            add(item, otherIDs: (row?.ids ?? []).filter { $0 != item.id }, countryCode: row?.cc ?? "")
        }

        // 2. Every other zone from the table, using the first identifier this macOS accepts.
        for row in table where !row.ids.contains(where: seen.contains) {
            guard let id = row.ids.first(where: { TimeZone(identifier: $0) != nil }) else { continue }
            add(
                makeItem(id: id, zhCity: row.zh, enCity: row.en, countryCode: row.cc),
                otherIDs: row.ids.filter { $0 != id },
                countryCode: row.cc
            )
        }

        // 3. Anything macOS knows that the table does not.
        for id in TimeZone.knownTimeZoneIdentifiers.sorted() where !seen.contains(id) {
            let city = id.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? id
            add(makeItem(id: id, zhCity: city, enCity: city, countryCode: ""), otherIDs: [], countryCode: "")
        }
        return result
    }()

    /// "葡萄牙 · 里斯本" / "Lisbon, Portugal"; just the city when it is the country (新加坡 / Singapore).
    private static func makeItem(id: String, zhCity: String, enCity: String, countryCode: String) -> FavoriteTimezone {
        // "中国香港特别行政区" → "中国香港"
        let zhCountry = countryCode.isEmpty ? nil : zhLocale.localizedString(forRegionCode: countryCode)?
            .replacingOccurrences(of: "特别行政区", with: "")
        let enCountry = countryCode.isEmpty ? nil : enLocale.localizedString(forRegionCode: countryCode)
        let zhName = (zhCountry.map { $0.hasSuffix(zhCity) ? $0 : "\($0) · \(zhCity)" }) ?? zhCity
        let enName = (enCountry.map { $0 == enCity ? enCity : "\(enCity), \($0)" }) ?? enCity
        return FavoriteTimezone(
            id: id,
            displayNameZh: zhName,
            displayNameEn: enName,
            alias: makeDefaultAlias(from: enCity, identifier: id)
        )
    }

    /// Every time zone: curated ones first, then the rest by current UTC offset.
    static func all(at date: Date = Date()) -> [FavoriteTimezone] {
        let curatedIDs = Set(curated.map(\.id))
        let rest = entries.map(\.item).filter { !curatedIDs.contains($0.id) }
        return curated + sortedByOffset(rest, at: date)
    }

    static var allSearchable: [FavoriteTimezone] { entries.map(\.item) }

    static func item(for identifier: String) -> FavoriteTimezone {
        if let found = curatedByID[identifier] {
            return found
        }
        if let entry = entries.first(where: { $0.item.id == identifier || $0.otherIDs.contains(identifier) }) {
            let item = entry.item
            return FavoriteTimezone(id: identifier, displayNameZh: item.displayNameZh, displayNameEn: item.displayNameEn, alias: item.alias)
        }
        let city = identifier.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? identifier
        return makeItem(id: identifier, zhCity: city, enCity: city, countryCode: "")
    }

    /// Matches city and country names in Chinese and English, the alias (SFO), IANA identifiers
    /// (old ones too, e.g. Asia/Calcutta), zone names (太平洋时间 / Pacific Time) and offsets
    /// (UTC+9, GMT+5:30, +8). Every query word must match. An empty query lists every time zone.
    static func search(_ query: String, at date: Date = Date()) -> [FavoriteTimezone] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty {
            return all(at: date)
        }
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        var scored: [(item: FavoriteTimezone, score: Int)] = []
        for entry in entries {
            let offset = entry.item.utcOffsetString(at: date).lowercased() // "utc+9", "utc+5:30"
            let offsetText = [offset, offset.replacingOccurrences(of: "utc", with: "gmt"), String(offset.dropFirst(3))]
                .joined(separator: "\u{1F}")
            let matchesAll = words.allSatisfy { word in
                entry.haystack.contains(word) || offsetText.split(separator: "\u{1F}").contains { $0 == word }
            }
            guard matchesAll else { continue }

            // Rank: name starts with the query, then a word in the name starts with it, then anything else.
            let names = [entry.item.displayNameZh, entry.item.displayNameEn, entry.item.shortCityName(isChinese: true), entry.item.shortCityName(isChinese: false)]
                .map { $0.lowercased() }
            var score = 2
            if names.contains(where: { $0.hasPrefix(trimmed) }) || entry.item.alias.lowercased() == trimmed {
                score = 0
            } else if names.contains(where: { $0.contains(trimmed) }) {
                score = 1
            }
            scored.append((entry.item, score))
        }

        let byOffset = sortedByOffset(scored.map(\.item), at: date)
        let rank = Dictionary(uniqueKeysWithValues: scored.map { ($0.item.id, $0.score) })
        let position = Dictionary(uniqueKeysWithValues: byOffset.enumerated().map { ($1.id, $0) })
        return scored.map(\.item).sorted { lhs, rhs in
            let l = rank[lhs.id] ?? 2, r = rank[rhs.id] ?? 2
            if l != r { return l < r }
            return (position[lhs.id] ?? 0) < (position[rhs.id] ?? 0)
        }
    }

    private static func sortedByOffset(_ items: [FavoriteTimezone], at date: Date) -> [FavoriteTimezone] {
        items.sorted { lhs, rhs in
            let l = lhs.timeZone.secondsFromGMT(for: date)
            let r = rhs.timeZone.secondsFromGMT(for: date)
            if l != r { return l < r }
            return lhs.displayNameEn.localizedStandardCompare(rhs.displayNameEn) == .orderedAscending
        }
    }

    private static func makeDefaultAlias(from city: String, identifier: String) -> String {
        let letters = city.uppercased().filter { $0.isLetter && $0.isASCII }
        if letters.count >= 3 {
            return String(letters.prefix(3))
        }
        if let abbr = TimeZone(identifier: identifier)?.abbreviation(), abbr.count <= 4 {
            return abbr.uppercased()
        }
        return String(identifier.uppercased().prefix(3))
    }
}
