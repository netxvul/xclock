import AppKit
import Foundation

enum MenuBarFormatter {
    private static let zhWeekdays = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
    private static let zhWeekdaysLong = ["", "星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
    private static let enWeekdays = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private static let enMonths = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func weekdayShort(_ weekday: Int, isChinese: Bool) -> String {
        guard weekday >= 1 && weekday <= 7 else { return "" }
        return isChinese ? zhWeekdays[weekday] : enWeekdays[weekday]
    }

    static func weekdayLong(_ weekday: Int, isChinese: Bool) -> String {
        guard weekday >= 1 && weekday <= 7 else { return "" }
        return isChinese ? zhWeekdaysLong[weekday] : enWeekdays[weekday]
    }

    static func timeString(
        for date: Date,
        in timeZone: TimeZone,
        use24Hour: Bool,
        showAmPm: Bool,
        showSeconds: Bool,
        isChinese: Bool
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute, .second], from: date)
        let h24 = c.hour ?? 0
        let min = c.minute ?? 0
        let sec = c.second ?? 0

        let core: String
        let ampm: String
        if use24Hour {
            core = showSeconds
                ? String(format: "%02d:%02d:%02d", h24, min, sec)
                : String(format: "%02d:%02d", h24, min)
            ampm = ""
        } else {
            let isPM = h24 >= 12
            let h12 = (h24 % 12 == 0) ? 12 : (h24 % 12)
            core = showSeconds
                ? String(format: "%d:%02d:%02d", h12, min, sec)
                : String(format: "%d:%02d", h12, min)
            if showAmPm {
                ampm = isChinese ? (isPM ? "下午" : "上午") : (isPM ? " PM" : " AM")
            } else {
                ampm = ""
            }
        }

        if !use24Hour && showAmPm && isChinese {
            return "\(ampm)\(core)"
        }
        return "\(core)\(ampm)"
    }

    static func dateSegmentString(
        for date: Date,
        in timeZone: TimeZone,
        showMonthDay: Bool,
        showWeekday: Bool,
        isChinese: Bool
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.month, .day, .weekday], from: date)
        let m = c.month ?? 1
        let d = c.day ?? 1
        let wd = c.weekday ?? 1

        var parts: [String] = []
        if isChinese {
            if showMonthDay { parts.append("\(m)月\(d)日") }
            if showWeekday { parts.append(weekdayShort(wd, isChinese: true)) }
        } else {
            if showWeekday { parts.append(weekdayShort(wd, isChinese: false)) }
            if showMonthDay {
                let mName = (m >= 1 && m < enMonths.count) ? enMonths[m] : "\(m)"
                parts.append("\(mName) \(d)")
            }
        }
        return parts.joined(separator: " ")
    }

    /// Dynamic menu bar ink that always resolves against the status button's current drawing appearance
    /// (avoiding static resolution from calling `.withAlphaComponent` directly on `NSColor.labelColor`).
    private static func dynamicMenuBarInk(alpha: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight]) == .darkAqua
                || appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight]) == .vibrantDark
            let base: NSColor = isDark ? .white : .black
            return base.withAlphaComponent(alpha)
        }
    }

    @MainActor
    static func attributedMenuBarTitle(
        for date: Date,
        settings: AppSettings,
        colonVisible: Bool = true,
        appearance: NSAppearance? = nil,
        agenda: MenuBarAgendaIndicator? = nil
    ) -> NSAttributedString {
        let zone = settings.activeTimezone
        let tz = zone.timeZone
        let isZh = settings.isChineseMenuBar

        let result = NSMutableAttributedString()
        let baseFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        // Omit `.foregroundColor` on primary segments so NSStatusBarButtonCell applies exact native
        // menu bar vibrancy (adapting automatically to wallpaper brightness, full-screen, and inactive screens).
        let primaryAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .kern: -0.1
        ]

        // 1. Optional Timezone Prefix (SHA / TYO / NYC)
        switch settings.prefixStyle {
        case .none:
            break
        case .short:
            let prefixFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            let prefixAttrs: [NSAttributedString.Key: Any] = [
                .font: prefixFont,
                .foregroundColor: dynamicMenuBarInk(alpha: 0.72),
                .baselineOffset: 0.25
            ]
            result.append(NSAttributedString(string: zone.alias, attributes: prefixAttrs))
            result.append(NSAttributedString(string: " ", attributes: [.font: baseFont]))
        case .pill:
            if let attachment = makeAppearanceMatchedPillAttachment(text: zone.alias, appearance: appearance) {
                result.append(NSAttributedString(attachment: attachment))
                result.append(NSAttributedString(string: " ", attributes: [.font: NSFont.systemFont(ofSize: 10)]))
            }
        }

        // 2. Date & Weekday Segment
        let dateStr = dateSegmentString(
            for: date,
            in: tz,
            showMonthDay: settings.showMonthDay,
            showWeekday: settings.showWeekday,
            isChinese: isZh
        )
        if !dateStr.isEmpty {
            result.append(NSAttributedString(string: dateStr + " ", attributes: primaryAttrs))
        }

        // 3. Time Segment (with optional colon flash)
        let timeStr = timeString(
            for: date,
            in: tz,
            use24Hour: settings.use24Hour,
            showAmPm: settings.showAmPm,
            showSeconds: settings.showSeconds,
            isChinese: isZh
        )

        if settings.flashColon && !colonVisible {
            let dimAttrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .foregroundColor: dynamicMenuBarInk(alpha: 0.28),
                .kern: -0.1
            ]
            for ch in timeStr {
                let s = String(ch)
                result.append(NSAttributedString(string: s, attributes: ch == ":" ? dimAttrs : primaryAttrs))
            }
        } else {
            result.append(NSAttributedString(string: timeStr, attributes: primaryAttrs))
        }

        // 4. Optional agenda hints: a dot in the next item's calendar color (red when a reminder is
        //    overdue), and the name and countdown of a meeting about to start.
        if let agenda {
            if let hex = agenda.dotColorHex, let color = nsColor(hex: hex) {
                result.append(NSAttributedString(string: " ", attributes: [.font: baseFont]))
                result.append(NSAttributedString(string: "●", attributes: [
                    .font: NSFont.systemFont(ofSize: 7.5, weight: .bold),
                    .foregroundColor: color,
                    .baselineOffset: 2.2
                ]))
            }
            if let text = agenda.upcomingText {
                result.append(NSAttributedString(string: " " + text, attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                    .kern: -0.1
                ]))
            }
        }

        return result
    }

    private static func nsColor(hex: String) -> NSColor? {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: 1
        )
    }

    @MainActor
    static func plainMenuBarString(for date: Date, settings: AppSettings) -> String {
        let zone = settings.activeTimezone
        let tz = zone.timeZone
        let isZh = settings.isChineseMenuBar
        var parts: [String] = []
        if settings.prefixStyle != .none {
            parts.append(zone.alias)
        }
        let dateStr = dateSegmentString(
            for: date,
            in: tz,
            showMonthDay: settings.showMonthDay,
            showWeekday: settings.showWeekday,
            isChinese: isZh
        )
        if !dateStr.isEmpty { parts.append(dateStr) }
        parts.append(timeString(
            for: date,
            in: tz,
            use24Hour: settings.use24Hour,
            showAmPm: settings.showAmPm,
            showSeconds: settings.showSeconds,
            isChinese: isZh
        ))
        return parts.joined(separator: " ")
    }

    @MainActor
    static func formattedCopyString(for date: Date, settings: AppSettings) -> String {
        let zone = settings.activeTimezone
        let tz = zone.timeZone
        switch settings.copyFormat {
        case .menuBar:
            return plainMenuBarString(for: date, settings: settings)
        case .full:
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            let c = cal.dateComponents([.year, .month, .day, .weekday], from: date)
            let wd = weekdayShort(c.weekday ?? 1, isChinese: settings.isChineseMenuBar)
            let time = timeString(
                for: date,
                in: tz,
                use24Hour: settings.use24Hour,
                showAmPm: settings.showAmPm,
                showSeconds: settings.showSeconds,
                isChinese: settings.isChineseMenuBar
            )
            return String(format: "%04d-%02d-%02d %@ %@ (%@)", c.year ?? 2026, c.month ?? 1, c.day ?? 1, wd, time, zone.utcOffsetString(at: date))
        case .iso8601:
            let fmt = ISO8601DateFormatter()
            fmt.timeZone = tz
            fmt.formatOptions = [.withInternetDateTime]
            return fmt.string(from: date)
        }
    }

    static func relativeDayAndDiffLabel(for zone: FavoriteTimezone, at date: Date, isChinese: Bool) -> String {
        let localDay = SimpleDate.from(date: date, in: .current)
        let targetDay = SimpleDate.from(date: date, in: zone.timeZone)
        let dayDiff = localDay.daysUntil(targetDay)

        let dayText: String
        if isChinese {
            dayText = dayDiff == 0 ? "今天" : (dayDiff > 0 ? "明天" : "昨天")
        } else {
            dayText = dayDiff == 0 ? "Today" : (dayDiff > 0 ? "Tomorrow" : "Yesterday")
        }

        let hrs = zone.localHourDifference(at: date)
        if abs(hrs) < 0.01 {
            return isChinese ? "\(dayText) · 同本地" : "\(dayText) · Local"
        }
        let formattedHrs: String
        if hrs.truncatingRemainder(dividingBy: 1) == 0 {
            formattedHrs = String(format: "%+.0fh", hrs)
        } else {
            formattedHrs = String(format: "%+.1fh", hrs)
        }
        return "\(dayText) · \(formattedHrs)"
    }

    static func isDaytime(in timeZone: TimeZone, at date: Date) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let hour = cal.component(.hour, from: date)
        return hour >= 7 && hour < 19
    }

    // MARK: - Appearance-Matched Rounded Badge Attachment

    /// Pill attachments by text and light/dark, so a tick reuses the image instead of building a new one.
    @MainActor private static var pillCache: [String: NSTextAttachment] = [:]

    @MainActor
    private static func makeAppearanceMatchedPillAttachment(text: String, appearance: NSAppearance?) -> NSTextAttachment? {
        let resolvedAppearance = appearance ?? NSApp.effectiveAppearance
        let match = resolvedAppearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight])
        let isDarkMenuBar = (match == .darkAqua || match == .vibrantDark)
        let cacheKey = "\(isDarkMenuBar ? "d" : "l")|\(text)"
        if let cached = pillCache[cacheKey] { return cached }
        let inkColor: NSColor = isDarkMenuBar ? .white : .black

        let font = NSFont.systemFont(ofSize: 9.5, weight: .bold)
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: inkColor.withAlphaComponent(0.92)
        ]
        let textSize = (text as NSString).size(withAttributes: textAttrs)
        let pillWidth = ceil(textSize.width) + 9
        let pillHeight: CGFloat = 15.5
        let size = NSSize(width: pillWidth, height: pillHeight)

        let image = NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5)
            inkColor.withAlphaComponent(isDarkMenuBar ? 0.18 : 0.11).setFill()
            path.fill()
            inkColor.withAlphaComponent(isDarkMenuBar ? 0.28 : 0.20).setStroke()
            path.lineWidth = 0.75
            path.stroke()

            // Center the capitals (not the whole line box, which includes descender and leading):
            // put the baseline so cap height sits in the middle of the pill. `draw(at:)` takes the
            // bottom of the line box, and the baseline is `ascender` below its top.
            let baselineY = (rect.height - font.capHeight) / 2.0
            let drawPoint = NSPoint(
                x: (rect.width - textSize.width) / 2.0,
                y: baselineY - (textSize.height - font.ascender)
            )
            (text as NSString).draw(at: drawPoint, withAttributes: textAttrs)
            return true
        }
        image.isTemplate = false

        let attachment = NSTextAttachment()
        attachment.image = image
        // An attachment's origin sits on the text baseline. Center the pill on the digits and CJK
        // characters of the 13 pt menu bar font, whose visual middle is half its cap height.
        let textFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let y = ((textFont.capHeight - size.height) / 2.0).rounded(toPlaces: 1)
        attachment.bounds = CGRect(x: 0, y: y, width: size.width, height: size.height)
        if pillCache.count > 16 { pillCache.removeAll() }
        pillCache[cacheKey] = attachment
        return attachment
    }
}

private extension CGFloat {
    func rounded(toPlaces places: Int) -> CGFloat {
        let factor = pow(10.0, CGFloat(places))
        return (self * factor).rounded() / factor
    }
}
