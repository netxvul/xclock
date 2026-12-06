import Foundation
import Observation

private struct HolidayBundlePayload: Codable {
    let years: [Int]?
    let days: [HolidayEntry]
}

@MainActor
@Observable
final class ChinaHolidayService {
    static let shared = ChinaHolidayService()

    private(set) var entriesByKey: [String: HolidayEntry] = [:]
    private(set) var coveredYears: [Int] = []
    private(set) var isUpdating: Bool = false
    private var refreshQueued = false
    private(set) var lastUpdateMessage: String?

    private init() {
        loadAllAvailableData()
    }

    func holiday(for date: SimpleDate) -> HolidayEntry? {
        entriesByKey[date.isoKey]
    }

    func holidayDetailText(for date: SimpleDate, isChinese: Bool) -> String? {
        guard let entry = holiday(for: date) else { return nil }
        if entry.isOffDay {
            // Compute contiguous holiday span for the same holiday name.
            var start = date
            while let prev = holiday(for: start.addingDays(-1)), prev.isOffDay, prev.name == entry.name {
                start = start.addingDays(-1)
            }
            var end = date
            while let next = holiday(for: end.addingDays(1)), next.isOffDay, next.name == entry.name {
                end = end.addingDays(1)
            }
            let totalDays = start.daysUntil(end) + 1
            if isChinese {
                if totalDays > 1 {
                    return "\(entry.name)放假（\(start.month)月\(start.day)日–\(end.month)月\(end.day)日，共 \(totalDays) 天）"
                }
                return "\(entry.name)法定放假（\(start.month)月\(start.day)日）"
            } else {
                return "\(entry.name) Holiday (\(start.month)/\(start.day)–\(end.month)/\(end.day), \(totalDays)d)"
            }
        } else {
            return isChinese ? "\(entry.name)调休补班" : "\(entry.name) Adjusted Workday"
        }
    }

    func nextUpcomingHoliday(after today: SimpleDate) -> UpcomingHolidayInfo? {
        // Find earliest off-day strictly after `today` whose previous day is not part of the same holiday.
        let offDays = entriesByKey.values
            .filter(\.isOffDay)
            .compactMap { entry -> (SimpleDate, HolidayEntry)? in
                guard let sd = parseSimpleDate(entry.date) else { return nil }
                return (sd, entry)
            }
            .sorted { $0.0 < $1.0 }

        for (sd, entry) in offDays where sd > today {
            if let prev = holiday(for: sd.addingDays(-1)), prev.isOffDay, prev.name == entry.name {
                continue
            }
            let remaining = today.daysUntil(sd)
            if remaining > 0 {
                return UpcomingHolidayInfo(name: entry.name, startDate: sd, daysRemaining: remaining)
            }
        }
        return nil
    }

    var coveredYearsLabel: String {
        guard let first = coveredYears.first, let last = coveredYears.last else {
            return "2025 – 2027"
        }
        return first == last ? "\(first)" : "\(first) – \(last)"
    }

    // MARK: - Loading & ICS Subscription
    //
    // Data sources, later ones win:
    // 1. china_holidays.json bundled with the app (offline fallback).
    // 2. Yearly JSON files downloaded by older versions (Application Support/xclock/holidays/*.json).
    // 3. The ICS subscription (AppSettings.holidayICSURL), cached as subscription.ics. For every
    //    year the subscription covers, it replaces the older data for that year entirely, so days
    //    the publisher removed do not linger.

    /// How often the subscription is refreshed automatically.
    private static let refreshInterval: TimeInterval = 24 * 60 * 60
    private var refreshTimer: Timer?

    /// When the cached subscription was last downloaded, if there is one.
    var lastSubscriptionSync: Date? {
        guard let url = subscriptionCacheURL(),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        return attrs[.modificationDate] as? Date
    }

    func loadAllAvailableData() {
        var merged: [String: HolidayEntry] = [:]

        // 1. Bundled offline JSON (Bundle.main for the .app, then Bundle.module for SwiftPM).
        if let url = bundledHolidayURL(),
           let data = try? Data(contentsOf: url),
           let payload = try? JSONDecoder().decode(HolidayBundlePayload.self, from: data) {
            for entry in payload.days { merged[entry.date] = entry }
        }

        // 2. Yearly JSON files downloaded by older versions.
        if let dir = cacheDirectoryURL(),
           let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files where file.pathExtension == "json" {
                if let data = try? Data(contentsOf: file),
                   let payload = try? JSONDecoder().decode(HolidayBundlePayload.self, from: data) {
                    for entry in payload.days { merged[entry.date] = entry }
                }
            }
        }

        // 3. ICS subscription.
        if let url = subscriptionCacheURL(),
           let data = try? Data(contentsOf: url),
           let text = HolidayICSParser.decode(data) {
            merged = Self.merging(subscribed: HolidayICSParser.parse(text), into: merged)
        }

        entriesByKey = merged
        coveredYears = Set(merged.keys.compactMap { Int($0.prefix(4)) }).sorted()
    }

    /// The subscription replaces the other data for the dates it spans, from its first day to its last.
    /// Whole years are not replaced: a feed that starts with New Year often lists the 30th and 31st of
    /// December before it, and that must not wipe the rest of that earlier year.
    nonisolated static func merging(subscribed: [HolidayEntry], into base: [String: HolidayEntry]) -> [String: HolidayEntry] {
        // ISO keys (yyyy-MM-dd) sort in date order.
        guard let first = subscribed.map(\.date).min(), let last = subscribed.map(\.date).max() else { return base }
        var merged = base.filter { key, _ in key < first || key > last }
        for entry in subscribed { merged[entry.date] = entry }
        return merged
    }

    /// Starts the automatic refresh: once now if the cache is missing or older than a day,
    /// then re-checked every few hours while the app runs.
    func startAutomaticRefresh() {
        Task { await refreshIfStale() }
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { _ in
            Task { @MainActor in await ChinaHolidayService.shared.refreshIfStale() }
        }
        // Let macOS batch this wake-up with others; the exact second does not matter.
        refreshTimer?.tolerance = 600
    }

    private func refreshIfStale() async {
        if let last = lastSubscriptionSync, Date().timeIntervalSince(last) < Self.refreshInterval { return }
        await refreshSubscription(isChinese: AppSettings.shared.isChineseUI, userInitiated: false)
    }

    /// Call after the subscription URL changed: drops the old subscription's data and downloads the new one.
    func subscriptionURLDidChange(isChinese: Bool) async {
        if let url = subscriptionCacheURL() {
            try? FileManager.default.removeItem(at: url)
        }
        loadAllAvailableData()
        await refreshSubscription(isChinese: isChinese, userInitiated: true)
    }

    /// Downloads the ICS subscription. On failure the previous data is kept.
    func refreshSubscription(isChinese: Bool, userInitiated: Bool = true) async {
        guard !isUpdating else {
            // The address may have changed while a download runs: fetch again once it ends.
            refreshQueued = true
            return
        }
        let address = AppSettings.shared.holidayICSURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            if userInitiated {
                lastUpdateMessage = isChinese
                    ? "未设置订阅地址，使用内置数据（\(coveredYearsLabel)）"
                    : "No subscription URL set. Using bundled data (\(coveredYearsLabel))"
            }
            return
        }
        guard let url = Self.normalizedSubscriptionURL(address) else {
            lastUpdateMessage = isChinese ? "订阅地址无效" : "Invalid subscription URL"
            return
        }

        isUpdating = true
        defer {
            isUpdating = false
            if refreshQueued {
                refreshQueued = false
                Task { await refreshSubscription(isChinese: isChinese, userInitiated: userInitiated) }
            }
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw URLError(.badServerResponse)
            }
            // The address changed during the download: this data is for the old one, so do not cache it.
            // The queued refresh fetches the new address.
            guard AppSettings.shared.holidayICSURL.trimmingCharacters(in: .whitespacesAndNewlines) == address else {
                refreshQueued = true
                return
            }
            guard let text = HolidayICSParser.decode(data), text.contains("BEGIN:VCALENDAR") else {
                lastUpdateMessage = isChinese ? "下载的内容不是 ICS 日历" : "The downloaded file is not an ICS calendar"
                return
            }
            let entries = HolidayICSParser.parse(text)
            guard !entries.isEmpty else {
                lastUpdateMessage = isChinese
                    ? "订阅里没有找到放假或补班安排"
                    : "No days off or make-up workdays found in the subscription"
                return
            }
            if let dest = subscriptionCacheURL() {
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: dest, options: .atomic)
            }
            loadAllAvailableData()
            let years = Set(entries.compactMap { Int($0.date.prefix(4)) }).sorted()
            let range = years.count > 1 ? "\(years.first!) – \(years.last!)" : "\(years.first ?? 0)"
            lastUpdateMessage = isChinese
                ? "已从订阅更新：\(range)，共 \(entries.count) 天"
                : "Updated from subscription: \(range), \(entries.count) days"
        } catch {
            lastUpdateMessage = isChinese
                ? "更新失败，继续使用现有数据（\(coveredYearsLabel)）"
                : "Update failed. Keeping existing data (\(coveredYearsLabel))"
        }
    }

    /// Accepts http(s) and webcal URLs; webcal is fetched over https.
    nonisolated static func normalizedSubscriptionURL(_ address: String) -> URL? {
        var text = address
        if text.lowercased().hasPrefix("webcal://") {
            text = "https://" + text.dropFirst("webcal://".count)
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host != nil else { return nil }
        return url
    }

    private func subscriptionCacheURL() -> URL? {
        cacheDirectoryURL()?.appendingPathComponent("subscription.ics")
    }

    private func bundledHolidayURL() -> URL? {
        if let mainURL = Bundle.main.url(forResource: "china_holidays", withExtension: "json") {
            return mainURL
        }
        return Bundle.module.url(forResource: "china_holidays", withExtension: "json")
    }

    private func cacheDirectoryURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("xclock/holidays", isDirectory: true)
    }

    private func parseSimpleDate(_ iso: String) -> SimpleDate? {
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else { return nil }
        return SimpleDate(year: y, month: m, day: d)
    }
}
