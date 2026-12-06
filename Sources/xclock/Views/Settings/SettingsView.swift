//
//  SettingsView.swift
//  xclock
//
//  The sidebar and the page it picks, with back and forward through the pages visited.
//  Laid out after the Kex settings window: a search field, the app's own row on top,
//  coloured page tiles in groups, and every page opening with its header.
//

import AppKit
import Observation
import SwiftUI

// MARK: - Tab Enum

enum SettingsTab: String, CaseIterable, Identifiable {
    case about
    case general
    case menuBar
    case timezones
    case calendar
    case events

    var id: Self { self }

    @MainActor
    func title(l10n: L10n) -> String {
        switch self {
        case .about: "xclock"
        case .general: l10n.tabGeneral
        case .menuBar: l10n.tabMenuBar
        case .timezones: l10n.tabTimezones
        case .calendar: l10n.tabCalendar
        case .events: l10n.tabEvents
        }
    }

    @MainActor
    func summary(l10n: L10n) -> String {
        switch self {
        case .about:
            l10n.t("运行状态、权限，以及日历和节假日数据的来源。", "Status, permissions, and where calendar and holiday data come from.")
        case .general:
            l10n.t("界面语言、点击菜单栏时钟的行为、复制时间的格式和登录时启动。", "Language, what clicking the clock does, the copy format, and launch at login.")
        case .menuBar:
            l10n.t("菜单栏里显示的日期、时间和日程提示。", "The date, time and agenda hints shown in the menu bar.")
        case .timezones:
            l10n.t("世界时钟里收藏的时区，以及它们的顺序。", "The time zones in the world clock, and their order.")
        case .calendar:
            l10n.t("农历、二十四节气、中国法定节假日和月历的显示方式。", "Lunar dates, solar terms, Chinese public holidays and the month view.")
        case .events:
            l10n.t("连接日历和提醒事项，选择显示哪些日历和列表。", "Connect Calendar and Reminders, and choose which calendars and lists to show.")
        }
    }

    /// Words a search also finds the page by.
    var keywords: String {
        switch self {
        case .about: "about version 版本 权限 permission 数据 data source 来源"
        case .general: "language 语言 click 点击 copy 复制 login 登录 启动 startup"
        case .menuBar: "menu bar 菜单栏 date 日期 weekday 星期 24 ampm 上午 下午 圆点 dot upcoming 即将开始 秒 seconds"
        case .timezones: "timezone time zone world clock 世界时钟 城市 city"
        case .calendar: "lunar 农历 solar term 节气 holiday 节假日 ics 订阅 week 周 月历"
        case .events: "calendar reminders 日程 提醒 eventkit 列表 list"
        }
    }

    var systemImage: String {
        switch self {
        case .about: "clock.fill"
        case .general: "gearshape.fill"
        case .menuBar: "menubar.rectangle"
        case .timezones: "globe"
        case .calendar: "calendar"
        case .events: "checklist"
        }
    }

    /// The page's colour, on its tile in the sidebar and its header.
    var tint: Color {
        switch self {
        case .about: Color(hex: 0x2B3A67)
        case .general: Color(hex: 0x7C7C84)
        case .menuBar: Color(hex: 0x1C6FE0)
        case .timezones: Color(hex: 0x138A9C)
        case .calendar: Color(hex: 0xD93A3A)
        case .events: Color(hex: 0xD97706)
        }
    }

    /// The sidebar's groups. The xclock row stands alone above them.
    static let sidebarGroups: [[SettingsTab]] = [
        [.about],
        [.general, .menuBar],
        [.timezones, .calendar, .events],
    ]
}

// MARK: - Navigation State (singleton so external code can set the tab)

@MainActor
@Observable
final class SettingsNavigation {
    static let shared = SettingsNavigation()

    var selectedTab: SettingsTab? = .general
    var showAddTimezoneSheet: Bool = false

    private init() {}
}

// MARK: - Version Helper

enum AppVersion {
    @MainActor
    static func displayString(l10n: L10n) -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return l10n.t("版本 \(version) (\(build))", "Version \(version) (\(build))")
    }
}

/// What needs the user: a permission xclock was refused.
@MainActor
enum SettingsIssues {
    static var count: Int {
        let eventKit = EventKitManager.shared
        let settings = AppSettings.shared
        var count = 0
        if settings.calendarIntegrationEnabled, eventKit.isCalendarDenied { count += 1 }
        if settings.remindersIntegrationEnabled, eventKit.isRemindersDenied { count += 1 }
        return count
    }
}

// MARK: - Main Settings View

struct SettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var navigation = SettingsNavigation.shared
    @State private var navigationHistory: [SettingsTab] = [SettingsNavigation.shared.selectedTab ?? .general]
    @State private var historyIndex = 0

    private var l10n: L10n { L10n(settings: settings) }
    private var activeTab: SettingsTab { navigation.selectedTab ?? .general }
    private var canGoBack: Bool { historyIndex > 0 }
    private var canGoForward: Bool { historyIndex < navigationHistory.count - 1 }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SettingsSidebarView(selectedTab: $navigation.selectedTab)
                .frame(width: 210)
                .navigationSplitViewColumnWidth(min: 210, ideal: 210, max: 210)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            SettingsDetailView(tab: activeTab)
        }
        .navigationTitle(l10n.settingsTitle)
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: SettingsWindowController.width, minHeight: 460)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { goBack() } label: { Image(systemName: "chevron.left") }
                    .disabled(!canGoBack)
                    .help(l10n.t("后退", "Back"))
                Button { goForward() } label: { Image(systemName: "chevron.right") }
                    .disabled(!canGoForward)
                    .help(l10n.t("前进", "Forward"))
            }
        }
        .onChange(of: navigation.selectedTab) { _, _ in recordNavigation() }
    }

    private func goBack() {
        guard canGoBack else { return }
        historyIndex -= 1
        navigation.selectedTab = navigationHistory[historyIndex]
    }

    private func goForward() {
        guard canGoForward else { return }
        historyIndex += 1
        navigation.selectedTab = navigationHistory[historyIndex]
    }

    /// Compares with where we are, not the end of the list: back and forward land here already moved,
    /// and a new page that happens to be next in the forward history is still a new step.
    private func recordNavigation() {
        guard let tab = navigation.selectedTab, navigationHistory[historyIndex] != tab else { return }
        navigationHistory = Array(navigationHistory.prefix(historyIndex + 1))
        navigationHistory.append(tab)
        historyIndex = navigationHistory.count - 1
    }
}

// MARK: - Sidebar

private struct SettingsSidebarView: View {
    @Binding var selectedTab: SettingsTab?
    @State private var settings = AppSettings.shared
    @State private var eventKit = EventKitManager.shared
    @State private var query = ""

    private var l10n: L10n { L10n(settings: settings) }

    private func matches(_ tab: SettingsTab) -> Bool {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return true }
        return [tab.title(l10n: l10n), tab.summary(l10n: l10n), tab.keywords]
            .contains { $0.lowercased().contains(text) }
    }

    var body: some View {
        let issues = SettingsIssues.count
        List(selection: $selectedTab) {
            ForEach(Array(SettingsTab.sidebarGroups.enumerated()), id: \.offset) { _, group in
                let tabs = group.filter(matches)
                if !tabs.isEmpty {
                    Section {
                        ForEach(tabs) { tab in
                            if tab == .about {
                                identityRow(issues: issues).tag(tab)
                            } else {
                                pageRow(tab, badge: tab == .events ? issues : 0).tag(tab)
                            }
                        }
                    }
                }
            }

            Text(AppVersion.displayString(l10n: l10n))
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .fontDesign(.monospaced)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .listRowSeparator(.hidden)
                .selectionDisabled()
        }
        .listStyle(.sidebar)
        .scrollEdgeEffectStyleSoftIfAvailable()
        .searchable(text: $query, placement: .sidebar, prompt: l10n.t("搜索", "Search"))
        .navigationTitle(l10n.settingsTitle)
        .onChange(of: query) { _, _ in
            // Searching lands on the first page that still shows.
            if let selectedTab, matches(selectedTab) { return }
            if let first = SettingsTab.sidebarGroups.joined().first(where: matches) { selectedTab = first }
        }
    }

    private func identityRow(issues: Int) -> some View {
        HStack(spacing: 10) {
            XClockLogo()
            VStack(alignment: .leading, spacing: 1) {
                Text("xclock").fontWeight(.semibold).foregroundStyle(.primary)
                let alarming = issues > 0 && selectedTab != .about
                Text(issues > 0 ? l10n.t("运行中 · \(issues) 个问题", "Running · \(issues) issue\(issues == 1 ? "" : "s")") : l10n.t("运行中", "Running"))
                    .font(.callout)
                    .fontWeight(alarming ? .semibold : .regular)
                    .foregroundStyle(alarming ? Color.settingsError : Color.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func pageRow(_ tab: SettingsTab, badge: Int) -> some View {
        HStack(spacing: 4) {
            Label { Text(tab.title(l10n: l10n)) } icon: { PageTile(tab: tab) }
                .foregroundStyle(.primary)
            Spacer()
            if badge > 0 {
                Text("\(badge)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Color(hex: 0xD93025), in: Capsule())
                    .accessibilityLabel(l10n.t("需要处理的问题", "Issues to fix"))
            }
        }
    }
}

// MARK: - Detail

private struct SettingsDetailView: View {
    let tab: SettingsTab
    @State private var settings = AppSettings.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Group {
            switch tab {
            case .about: AboutSettingsPane()
            case .general: GeneralSettingsPane()
            case .menuBar: MenuBarSettingsPane()
            case .timezones: TimezoneSettingsPane()
            case .calendar: CalendarSettingsPane()
            case .events: EventKitSettingsPane()
            }
        }
        .navigationTitle(tab.title(l10n: l10n))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
