import Foundation

/// Parses a China public holiday ICS calendar (for example
/// https://raw.githubusercontent.com/lanceliao/china-holiday-calender/master/holidayCal.ics)
/// into per-day `HolidayEntry` values.
///
/// Each VEVENT's SUMMARY decides the kind of day:
/// - contains "班" (补班 / 上班 / （班）) → make-up workday
/// - contains "假" or "休" (假期 / 放假 / （休）) → day off
/// - anything else is ignored, so festivals that are not days off do not get a badge.
/// The holiday name is the SUMMARY without those markers, e.g. "春节 补班 第1天/共2天" → "春节".
enum HolidayICSParser {
    /// Decodes downloaded or cached ICS bytes. Folded lines are joined before decoding: RFC 5545 folds at
    /// 75 octets, and some servers split a multi-byte character (a Chinese SUMMARY) across the fold, which
    /// is invalid UTF-8 until the halves are joined again.
    static func decode(_ data: Data) -> String? {
        var bytes = [UInt8]()
        bytes.reserveCapacity(data.count)
        let raw = [UInt8](data)
        var i = 0
        while i < raw.count {
            // CRLF or LF followed by a space or tab is a fold: drop all of it.
            if raw[i] == 0x0D, i + 2 < raw.count, raw[i + 1] == 0x0A, raw[i + 2] == 0x20 || raw[i + 2] == 0x09 {
                i += 3
                continue
            }
            if raw[i] == 0x0A, i + 1 < raw.count, raw[i + 1] == 0x20 || raw[i + 1] == 0x09 {
                i += 2
                continue
            }
            bytes.append(raw[i])
            i += 1
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    static func parse(_ text: String) -> [HolidayEntry] {
        var entries: [String: HolidayEntry] = [:]
        var inEvent = false
        // Components inside an event (VALARM) have their own SUMMARY and DESCRIPTION; skip them.
        var nestedDepth = 0
        var props: [String: String] = [:]

        for line in unfoldedLines(text) {
            let upper = line.uppercased()
            if upper == "BEGIN:VEVENT" {
                inEvent = true
                nestedDepth = 0
                props = [:]
                continue
            }
            if upper == "END:VEVENT" {
                inEvent = false
                for entry in entriesForEvent(props) {
                    entries[entry.date] = entry
                }
                continue
            }
            if inEvent, upper.hasPrefix("BEGIN:") {
                nestedDepth += 1
                continue
            }
            if inEvent, upper.hasPrefix("END:") {
                nestedDepth = max(0, nestedDepth - 1)
                continue
            }
            guard inEvent, nestedDepth == 0, let colon = line.firstIndex(of: ":") else { continue }
            let head = line[..<colon]
            let name = head.split(separator: ";", maxSplits: 1).first.map(String.init)?.uppercased() ?? ""
            let value = String(line[line.index(after: colon)...])
            if props[name] == nil { props[name] = value }
        }

        return entries.values.sorted { $0.date < $1.date }
    }

    // MARK: - Helpers

    /// Joins folded lines (RFC 5545: a line starting with a space or tab continues the previous one).
    private static func unfoldedLines(_ text: String) -> [String] {
        var lines: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else {
                lines.append(String(raw))
            }
        }
        return lines.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func entriesForEvent(_ props: [String: String]) -> [HolidayEntry] {
        guard let summaryRaw = props["SUMMARY"], let start = day(from: props["DTSTART"]) else { return [] }
        let summary = unescape(summaryRaw)

        let isOffDay: Bool
        if summary.contains("班") {
            isOffDay = false
        } else if summary.contains("假") || summary.contains("休") {
            isOffDay = true
        } else {
            return []
        }
        let name = holidayName(from: summary)

        // All-day events may span several days; DTEND is exclusive.
        var days = [start]
        if let dtEnd = props["DTEND"], !dtEnd.contains("T"), let end = day(from: dtEnd) {
            var cursor = start.addingDays(1)
            while cursor < end && days.count < 31 {
                days.append(cursor)
                cursor = cursor.addingDays(1)
            }
        }
        return days.map { HolidayEntry(name: name, date: $0.isoKey, isOffDay: isOffDay) }
    }

    /// Reads the date of a DTSTART / DTEND value: `20270101`, `20231007T090000` or `20231007T010000Z`.
    /// UTC times are converted to China time (UTC+8) before taking the day.
    static func day(from value: String?) -> SimpleDate? {
        guard let value, value.count >= 8 else { return nil }
        let digits = value.prefix(8)
        guard let y = Int(digits.prefix(4)),
              let m = Int(digits.dropFirst(4).prefix(2)),
              let d = Int(digits.dropFirst(6).prefix(2)),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        let date = SimpleDate(year: y, month: m, day: d)
        if value.hasSuffix("Z"), let tIndex = value.firstIndex(of: "T") {
            let time = value[value.index(after: tIndex)...].dropLast()
            guard time.count >= 4, let hour = Int(time.prefix(2)), let minute = Int(time.dropFirst(2).prefix(2)) else {
                return date
            }
            // Minutes past midnight in China time; 24 * 60 or more is the next day.
            let chinaMinutes = hour * 60 + minute + 8 * 60
            return chinaMinutes >= 24 * 60 ? date.addingDays(1) : date
        }
        return date
    }

    private static func holidayName(from summary: String) -> String {
        var text = summary
        // Drop bracketed markers such as （休） / (班).
        for (open, close) in [("（", "）"), ("(", ")"), ("[", "]"), ("【", "】")] {
            while let o = text.range(of: open), let c = text.range(of: close, range: o.upperBound..<text.endIndex) {
                text.removeSubrange(o.lowerBound..<c.upperBound)
            }
        }
        // "元旦 假期 第1天/共3天" → "元旦"
        var name = text.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? text
        let suffixes = ["调休上班", "补班", "上班", "调休", "放假", "假期", "休息", "休", "班"]
        var changed = true
        while changed {
            changed = false
            for suffix in suffixes where name.count > suffix.count && name.hasSuffix(suffix) {
                name.removeLast(suffix.count)
                changed = true
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? summary.trimmingCharacters(in: .whitespaces) : name
    }

    /// RFC 5545 text unescaping in one pass, so `\\n` (an escaped backslash, then "n") gives a backslash and "n", not a space.
    static func unescape(_ value: String) -> String {
        var result = ""
        var iterator = value.makeIterator()
        while let ch = iterator.next() {
            guard ch == "\\", let next = iterator.next() else {
                result.append(ch)
                continue
            }
            switch next {
            case "n", "N": result.append(" ")
            default: result.append(next)
            }
        }
        return result
    }
}
