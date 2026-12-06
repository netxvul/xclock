import AppKit
import SwiftUI

/// The xclock page, behind the app's own row at the top of the sidebar: what it needs,
/// whether it has it, and where its data comes from. Laid out after the Kex status page.
struct AboutSettingsPane: View {
    @State private var settings = AppSettings.shared
    @State private var holidays = ChinaHolidayService.shared
    @State private var eventKit = EventKitManager.shared
    @State private var navigation = SettingsNavigation.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .about)

            SettingsSection(l10n.t("权限", "Permissions")) {
                permissionRow(
                    title: l10n.t("日历", "Calendar"),
                    tag: l10n.t("可选", "Optional"),
                    help: l10n.t("在日历面板和菜单栏里显示日程。只在本机读取，不会上传。", "Shows events in the calendar panel and the menu bar. Read on this Mac only."),
                    granted: eventKit.hasCalendarAccess,
                    denied: eventKit.isCalendarDenied,
                    reminders: false
                )
                permissionRow(
                    title: l10n.t("提醒事项", "Reminders"),
                    tag: l10n.t("可选", "Optional"),
                    help: l10n.t("在日历面板里显示提醒事项，逾期时菜单栏圆点变红。", "Shows reminders in the calendar panel; the menu bar dot turns red when one is overdue."),
                    granted: eventKit.hasRemindersAccess,
                    denied: eventKit.isRemindersDenied,
                    reminders: true
                )
                LabeledContent {
                    Button(l10n.t("前往「通用」", "Go to General")) { navigation.selectedTab = .general }
                } label: {
                    DescribedLabel(
                        title: l10n.t("登录项", "Login Item"),
                        detail: settings.launchAtLogin
                            ? l10n.t("已开启：登录时会打开 xclock。", "On: xclock opens when you log in.")
                            : l10n.t("未开启：登录后需要手动打开 xclock。", "Off: open xclock yourself after you log in.")
                    )
                }
                .settingsRowMinHeight()
            }

            SettingsSection(l10n.t("数据来源", "Data Sources")) {
                sourceRow(l10n.t("日历与提醒", "Calendar & Reminders"), l10n.t("本机 EventKit，不上传", "Local EventKit, never uploaded"))
                sourceRow(l10n.t("农历", "Lunar Dates"), l10n.t("本机计算", "Computed on this Mac"))
                sourceRow(l10n.t("二十四节气", "Solar Terms"), l10n.t("香港天文台 1901–2100", "Hong Kong Observatory, 1901–2100"))
                sourceRow(
                    l10n.t("法定节假日", "Public Holidays"),
                    l10n.t("ICS 订阅 + 内置数据 · \(holidays.coveredYearsLabel)", "ICS subscription + bundled · \(holidays.coveredYearsLabel)")
                )
                sourceRow(l10n.t("时区名称", "Time Zone Names"), "Unicode CLDR")
            }

            SettingsSection(l10n.t("关于", "About")) {
                sourceRow(l10n.t("版本", "Version"), AppVersion.displayString(l10n: l10n))
                sourceRow(l10n.t("界面", "Interface"), l10n.t("Liquid Glass（macOS 26 及以上）", "Liquid Glass (macOS 26 and later)"))
            }
        }
        .settingsFormStyle()
        .onAppear { eventKit.refreshSources() }
    }

    private func permissionRow(title: String, tag: String, help: String, granted: Bool, denied: Bool, reminders: Bool) -> some View {
        LabeledContent {
            if granted {
                TonePill(text: l10n.t("已允许", "Allowed"), tone: .accent)
            } else if denied {
                Button(l10n.t("打开隐私设置…", "Privacy Settings…")) {
                    eventKit.openPrivacySettings(reminders: reminders)
                }
            } else {
                Button(l10n.t("允许访问…", "Allow Access…")) {
                    Task {
                        if reminders {
                            _ = await eventKit.requestRemindersAccess()
                        } else {
                            _ = await eventKit.requestCalendarAccess()
                        }
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                DescribedLabel(title: title, detail: help, tag: tag)
                if denied {
                    Text(l10n.t("没有权限，日程和提醒不会显示。", "No access: events and reminders won't show."))
                        .font(.callout)
                        .foregroundStyle(Color.settingsError)
                        .padding(.top, 2)
                }
            }
        }
        .settingsRowMinHeight()
    }

    private func sourceRow(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value)
                .foregroundStyle(Color.settingsText2)
                .monospacedDigit()
        }
    }
}
