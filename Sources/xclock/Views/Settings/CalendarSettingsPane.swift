import SwiftUI

struct CalendarSettingsPane: View {
    @State private var settings = AppSettings.shared
    @State private var holidays = ChinaHolidayService.shared

    private var l10n: L10n { L10n(settings: settings) }
    @State private var subscriptionDraft = AppSettings.shared.holidayICSURL

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .calendar)

            Section {
                DescribedToggle(title: l10n.t("农历与传统节日", "Lunar Dates & Festivals"), isOn: $settings.showLunarCalendar)
                DescribedToggle(
                    title: l10n.t("二十四节气", "24 Solar Terms"),
                    detail: l10n.t("1901–2100 年使用香港天文台数据", "Hong Kong Observatory data for 1901–2100"),
                    isOn: $settings.showSolarTerms
                )
                .disabled(!settings.showLunarCalendar)
            } header: {
                SettingsSectionTitle(title: l10n.t("农历", "Lunar Calendar"))
            } footer: {
                Text(l10n.t(
                    "无论菜单栏选的是哪个时区，日历里都会显示农历日期和传统节日。",
                    "Lunar dates and traditional festivals show in the calendar for any time zone."
                ))
            }

            Section {
                DescribedToggle(
                    title: l10n.t("休 / 班 角标", "Holiday & Workday Badges"),
                    detail: l10n.t("绿色「休」是放假，红色「班」是调休上班", "Green marks days off, red marks make-up workdays"),
                    isOn: $settings.showStatutoryHolidays
                )
                Picker(l10n.t("显示范围", "Show For"), selection: $settings.statutoryHolidayScope) {
                    Text(l10n.t("仅中国时区", "China Time Zones Only")).tag(StatutoryHolidayScope.chinaOnly)
                    Text(l10n.t("所有时区", "All Time Zones")).tag(StatutoryHolidayScope.allTimezones)
                }
                .pickerStyle(.menu)
                .disabled(!settings.showStatutoryHolidays)
                DescribedToggle(title: l10n.t("下一个假期倒计时", "Countdown to Next Holiday"), isOn: $settings.showHolidayCountdown)
                    .disabled(!settings.showStatutoryHolidays)

                VStack(alignment: .leading, spacing: 6) {
                    DescribedLabel(title: l10n.t("ICS 订阅地址", "ICS Subscription URL"), detail: subscriptionStatus)
                    TextField(l10n.t("ICS 订阅地址", "ICS Subscription URL"), text: $subscriptionDraft, prompt: Text(AppSettings.defaultHolidayICSURL))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(applySubscriptionURL)
                    HStack(spacing: 8) {
                        if subscriptionDraft.trimmingCharacters(in: .whitespacesAndNewlines) != settings.holidayICSURL {
                            Button(l10n.t("应用", "Apply"), action: applySubscriptionURL)
                                .controlSize(.small)
                                .disabled(holidays.isUpdating)
                        } else {
                            Button(l10n.t("立即更新", "Update Now")) {
                                Task { await holidays.refreshSubscription(isChinese: settings.isChineseUI) }
                            }
                            .controlSize(.small)
                            .disabled(holidays.isUpdating || settings.holidayICSURL.isEmpty)
                        }
                        Button(l10n.t("恢复默认", "Use Default")) {
                            subscriptionDraft = AppSettings.defaultHolidayICSURL
                            applySubscriptionURL()
                        }
                        .controlSize(.small)
                        .disabled(holidays.isUpdating || settings.holidayICSURL == AppSettings.defaultHolidayICSURL)
                        if holidays.isUpdating {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
            } header: {
                SettingsSectionTitle(title: l10n.t("中国法定节假日", "China Public Holidays"))
            } footer: {
                Text(holidayDataFooter)
            }

            SettingsSection(l10n.t("月历", "Month View")) {
                Picker(l10n.t("每周起始日", "First Day of Week"), selection: $settings.weekStart) {
                    Text(l10n.t("周一", "Monday")).tag(WeekStartDay.monday)
                    Text(l10n.t("周日", "Sunday")).tag(WeekStartDay.sunday)
                }
                .pickerStyle(.segmented)
                DescribedToggle(title: l10n.t("显示周数", "Week Numbers"), isOn: $settings.showWeekNumbers)
            }
        }
        .settingsFormStyle()
    }

    private func applySubscriptionURL() {
        let trimmed = subscriptionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        subscriptionDraft = trimmed
        guard trimmed != settings.holidayICSURL else { return }
        settings.holidayICSURL = trimmed
        Task { await holidays.subscriptionURLDidChange(isChinese: settings.isChineseUI) }
    }

    /// One line under the URL: last update and the years covered.
    private var subscriptionStatus: String {
        let range = holidays.coveredYearsLabel
        if settings.holidayICSURL.isEmpty {
            return l10n.t("未订阅 · 使用内置数据 \(range)", "Not subscribed · bundled data \(range)")
        }
        guard let last = holidays.lastSubscriptionSync else {
            return l10n.t("每天自动更新 · 覆盖 \(range)", "Updates daily · covers \(range)")
        }
        let when = last.formatted(date: .abbreviated, time: .shortened)
        return l10n.t("每天自动更新 · 上次更新 \(when) · 覆盖 \(range)", "Updates daily · last updated \(when) · covers \(range)")
    }

    private var holidayDataFooter: String {
        if let message = holidays.lastUpdateMessage { return message }
        return l10n.t(
            "订阅不可用时使用 App 内置的放假安排；清空地址即取消订阅。",
            "Bundled data is used when the subscription is unavailable. Clear the URL to unsubscribe."
        )
    }
}
