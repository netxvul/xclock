import AppKit
import SwiftUI

struct MenuBarSettingsPane: View {
    @State private var settings = AppSettings.shared
    @State private var clock = ClockEngine.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .menuBar)

            Section {
                MenuBarLivePreview()
            } footer: {
                Text(l10n.t("预览会随下面的设置实时变化。", "The preview updates as you change the options below."))
            }

            SettingsSection(l10n.t("显示内容", "Show")) {
                DescribedToggle(title: l10n.t("日期", "Date"), isOn: $settings.showMonthDay)
                DescribedToggle(title: l10n.t("星期", "Day of the Week"), isOn: $settings.showWeekday)
                DescribedToggle(
                    title: l10n.t("秒", "Seconds"),
                    detail: l10n.t("显示秒或闪烁分隔符时每秒刷新，否则每分钟刷新，更省电", "Seconds or flashing separators refresh every second; otherwise every minute, to save power"),
                    isOn: $settings.showSeconds
                )
                DescribedToggle(title: l10n.t("闪烁时间分隔符", "Flash Time Separators"), isOn: $settings.flashColon)
            }

            Section {
                DescribedToggle(
                    title: l10n.t("今天有安排时显示圆点", "Dot When Today Has Plans"),
                    detail: l10n.t("颜色取自下一个日程的日历；有逾期提醒时变红", "In the next event's calendar color; red when a reminder is overdue"),
                    isOn: $settings.menuBarAgendaDot
                )
                DescribedToggle(
                    title: l10n.t("日程即将开始时显示名称和倒计时", "Show Upcoming Event & Countdown"),
                    detail: l10n.t(
                        "开始前 \(MenuBarAgendaIndicator.upcomingLeadMinutes) 分钟起显示，开始后显示「进行中」\(MenuBarAgendaIndicator.inProgressMinutes) 分钟",
                        "From \(MenuBarAgendaIndicator.upcomingLeadMinutes) minutes before it starts until \(MenuBarAgendaIndicator.inProgressMinutes) minutes after"
                    ),
                    isOn: $settings.menuBarUpcomingEvent
                )
            } header: {
                SettingsSectionTitle(title: l10n.t("日程提示", "Event Hints"))
            } footer: {
                Text(l10n.t(
                    "全天日程不计入；需要在「日程与提醒」里允许访问。",
                    "All-day events are not counted. Needs access in Events & Reminders."
                ))
            }

            SettingsSection(l10n.t("时间格式", "Time Format")) {
                DescribedToggle(title: l10n.t("24 小时制", "24-Hour Clock"), isOn: $settings.use24Hour)
                DescribedToggle(title: l10n.t("显示上午 / 下午", "Show AM/PM"), isOn: $settings.showAmPm)
                    .disabled(settings.use24Hour)
                Picker(l10n.t("时区前缀", "Time Zone Prefix"), selection: $settings.prefixStyle) {
                    Text(l10n.t("不显示", "Hidden")).tag(PrefixStyle.none)
                    Text(l10n.t("文字代码", "Text Code")).tag(PrefixStyle.short)
                    Text(l10n.t("胶囊标签", "Capsule")).tag(PrefixStyle.pill)
                }
                .pickerStyle(.menu)
                Picker(l10n.t("日期语言", "Date Language"), selection: $settings.menuBarLocale) {
                    Text(l10n.t("跟随界面语言", "Same as App")).tag(MenuBarLocaleMode.followUI)
                    Text("中文").tag(MenuBarLocaleMode.chinese)
                    Text("English").tag(MenuBarLocaleMode.english)
                }
                .pickerStyle(.menu)
            }

            SettingsSection(l10n.t("系统时钟", "System Clock")) {
                LabeledContent {
                    Button(l10n.t("打开控制中心设置…", "Control Center Settings…")) {
                        openSystemControlCenterSettings()
                    }
                    .controlSize(.small)
                } label: {
                    DescribedLabel(
                        title: l10n.t("改为模拟时钟", "Switch to Analog"),
                        detail: l10n.t("菜单栏就不会出现两个文字时钟", "So the menu bar doesn't show two text clocks")
                    )
                }
            }
        }
        .settingsFormStyle()
        .onChange(of: settings.showSeconds) { _, _ in clock.refreshAndReschedule() }
        .onChange(of: settings.flashColon) { _, _ in clock.refreshAndReschedule() }
    }

    private func openSystemControlCenterSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Live Preview

/// A small wallpaper with a translucent menu bar strip that shows the clock exactly as configured.
private struct MenuBarLivePreview: View {
    @State private var settings = AppSettings.shared
    @State private var clock = ClockEngine.shared
    @Environment(\.colorScheme) private var colorScheme

    private var wallpaper: [Color] {
        colorScheme == .dark
            ? [Color(red: 0.10, green: 0.14, blue: 0.30), Color(red: 0.28, green: 0.16, blue: 0.38)]
            : [Color(red: 0.62, green: 0.78, blue: 0.98), Color(red: 0.86, green: 0.74, blue: 0.96)]
    }

    var body: some View {
        let now = clock.now
        let zone = settings.activeTimezone
        let datePart = MenuBarFormatter.dateSegmentString(
            for: now,
            in: zone.timeZone,
            showMonthDay: settings.showMonthDay,
            showWeekday: settings.showWeekday,
            isChinese: settings.isChineseMenuBar
        )
        let timePart = MenuBarFormatter.timeString(
            for: now,
            in: zone.timeZone,
            use24Hour: settings.use24Hour,
            showAmPm: settings.showAmPm,
            showSeconds: settings.showSeconds,
            isChinese: settings.isChineseMenuBar
        )
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        // The same dot and countdown as the real menu bar, from today's calendar data.
        let agenda = MenuBarAgendaIndicator.make(
            snapshot: EventKitManager.shared.menuBarAgenda,
            now: now,
            showDot: settings.menuBarAgendaDot,
            showUpcoming: settings.menuBarUpcomingEvent,
            isChinese: settings.isChineseMenuBar
        )

        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    switch settings.prefixStyle {
                    case .none:
                        EmptyView()
                    case .short:
                        Text(zone.alias)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    case .pill:
                        Text(zone.alias)
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.14)))
                    }
                    if !datePart.isEmpty {
                        Text(datePart)
                    }
                    Text(timePart)
                        .monospacedDigit()
                    if let hex = agenda.dotColorHex {
                        Circle()
                            .fill(Color(hex: hex) ?? .accentColor)
                            .frame(width: 6, height: 6)
                    }
                    if let text = agenda.upcomingText {
                        Text(text)
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)

                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Image(systemName: "switch.2")
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(.regularMaterial)

            Spacer(minLength: 0)
        }
        .frame(height: 78)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n(settings: settings).t("菜单栏预览", "Menu bar preview"))
    }
}
