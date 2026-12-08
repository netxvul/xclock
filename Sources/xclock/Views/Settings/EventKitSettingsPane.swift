import SwiftUI

struct EventKitSettingsPane: View {
    @State private var settings = AppSettings.shared
    @State private var eventKit = EventKitManager.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .events)

            Section {
                connectionRow(
                    title: l10n.t("日历", "Calendar"),
                    systemImage: "calendar",
                    tint: SettingsTab.calendar.tint,
                    connected: eventKit.hasCalendarAccess,
                    denied: eventKit.isCalendarDenied,
                    count: eventKit.calendarSources.count,
                    unitZh: "个日历",
                    unitEn: "calendars",
                    isOn: $settings.calendarIntegrationEnabled,
                    isReminders: false
                )
                connectionRow(
                    title: l10n.t("提醒事项", "Reminders"),
                    systemImage: "checklist",
                    tint: SettingsTab.events.tint,
                    connected: eventKit.hasRemindersAccess,
                    denied: eventKit.isRemindersDenied,
                    count: eventKit.reminderLists.count,
                    unitZh: "个列表",
                    unitEn: "lists",
                    isOn: $settings.remindersIntegrationEnabled,
                    isReminders: true
                )
            } header: {
                SettingsSectionTitle(title: l10n.t("连接", "Connections"))
            } footer: {
                Text(l10n.t(
                    "只在本机通过 EventKit 读取，不会上传任何数据。",
                    "Read locally through EventKit. Nothing is uploaded."
                ))
            }

            if eventKit.hasCalendarAccess && !eventKit.calendarSources.isEmpty {
                SettingsSection(l10n.t("显示的日历", "Calendars")) {
                    ForEach(eventKit.calendarSources) { source in
                        sourceToggle(source, isOn: calendarBinding(for: source.id), hollow: false)
                            .disabled(!settings.calendarIntegrationEnabled)
                    }
                }
            }

            if eventKit.hasRemindersAccess && !eventKit.reminderLists.isEmpty {
                SettingsSection(l10n.t("显示的提醒事项列表", "Reminder Lists")) {
                    ForEach(eventKit.reminderLists) { list in
                        sourceToggle(list, isOn: reminderListBinding(for: list.id), hollow: true)
                            .disabled(!settings.remindersIntegrationEnabled)
                    }
                }
            }

            SettingsSection(l10n.t("显示", "Display")) {
                Picker(selection: $settings.agendaDayCount) {
                    ForEach(Array(AppSettings.agendaDayCountRange), id: \.self) { days in
                        Text(settings.isChineseUI ? "\(days) 天" : (days == 1 ? "1 day" : "\(days) days")).tag(days)
                    }
                } label: {
                    DescribedLabel(
                        title: l10n.t("日程显示天数", "Agenda Days"),
                        detail: l10n.t(
                            "日历面板从选中那天起显示几天的日程；这几天都没有安排时不显示日程区域",
                            "How many days of events the calendar panel lists, starting from the selected day. Hidden when they are all empty."
                        )
                    )
                }
                .pickerStyle(.menu)
                .settingsRowMinHeight()
                DescribedToggle(title: l10n.t("日期下显示彩色圆点", "Colored Dots Under Dates"), isOn: $settings.showCalendarDots)
                DescribedToggle(
                    title: l10n.t("按菜单栏时区换算时间", "Convert Times to Menu Bar Time Zone"),
                    detail: l10n.t("菜单栏切到纽约或东京时，日程和提醒按当地时间显示", "Events and reminders follow the menu bar time zone, such as New York or Tokyo"),
                    isOn: $settings.convertEventsToActiveTimezone
                )
                DescribedToggle(title: l10n.t("显示已完成的提醒事项", "Show Completed Reminders"), isOn: $settings.showCompletedReminders)
                DescribedToggle(
                    title: l10n.t("显示分类筛选", "Show Category Filter"),
                    detail: l10n.t("在日程列表上方显示「全部 / 日程 / 任务」", "Show All / Events / Tasks above the agenda"),
                    isOn: $settings.showAgendaFilter
                )
                .disabled(!(settings.calendarIntegrationEnabled && settings.remindersIntegrationEnabled))
            }
        }
        .settingsFormStyle()
        .onAppear {
            eventKit.refreshSources()
        }
    }

    // MARK: Rows

    private func connectionRow(
        title: String,
        systemImage: String,
        tint: Color,
        connected: Bool,
        denied: Bool,
        count: Int,
        unitZh: String,
        unitEn: String,
        isOn: Binding<Bool>,
        isReminders: Bool
    ) -> some View {
        let status: (pill: String, tone: TonePill.Tone, help: String) = {
            if connected {
                return (l10n.t("已允许", "Allowed"), .ok, l10n.t("已连接 \(count) \(unitZh)。", "\(count) \(unitEn) connected."))
            } else if denied {
                return (l10n.t("未允许", "Denied"), .err, l10n.t("没有权限，请在系统设置的「隐私与安全性」中允许。", "Access denied. Allow it in Privacy & Security."))
            } else {
                return (l10n.t("未连接", "Not Connected"), .plain, l10n.t("连接后在日历面板里显示。", "Connect to show it in the calendar panel."))
            }
        }()

        return HStack(alignment: .top, spacing: 12) {
            SettingsIconTile(systemImage: systemImage, tint: tint, size: 28, corner: 7)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                    TonePill(text: status.pill, tone: status.tone)
                }
                .frame(minHeight: 22)
                Text(status.help)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Group {
            if connected {
                Toggle(title, isOn: isOn)
                    .labelsHidden()
                    .toggleStyle(.settingsSwitch)
            } else if denied {
                Button(l10n.t("打开隐私设置…", "Privacy Settings…")) {
                    eventKit.openPrivacySettings(reminders: isReminders)
                }
            } else {
                Button(l10n.t("连接…", "Connect…")) {
                    Task {
                        if isReminders {
                            _ = await eventKit.requestRemindersAccess()
                        } else {
                            _ = await eventKit.requestCalendarAccess()
                        }
                    }
                }
            }
            }
            .padding(.top, 1)
        }
    }

    private func sourceToggle(_ source: CalendarSourceInfo, isOn: Binding<Bool>, hollow: Bool) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Group {
                    if hollow {
                        Circle()
                            .strokeBorder(source.color, lineWidth: 1.8)
                    } else {
                        Circle()
                            .fill(source.color)
                    }
                }
                .frame(width: 10, height: 10)
                DescribedLabel(title: source.title, detail: source.accountName.isEmpty ? nil : source.accountName)
            }
        }
        .toggleStyle(.settingsSwitch)
    }

    // MARK: Bindings

    private func calendarBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.disabledCalendarIDs.contains(id) },
            set: { enabled in
                if enabled {
                    settings.disabledCalendarIDs.remove(id)
                } else {
                    settings.disabledCalendarIDs.insert(id)
                }
            }
        )
    }

    private func reminderListBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.disabledReminderListIDs.contains(id) },
            set: { enabled in
                if enabled {
                    settings.disabledReminderListIDs.remove(id)
                } else {
                    settings.disabledReminderListIDs.insert(id)
                }
            }
        )
    }
}
