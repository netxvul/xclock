import SwiftUI

struct GeneralSettingsPane: View {
    @State private var settings = AppSettings.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .general)

            SettingsSection(l10n.t("语言", "Language")) {
                Picker(selection: $settings.uiLanguage) {
                    Text(l10n.t("跟随系统", "Follow System")).tag(UILanguage.system)
                    Text("简体中文").tag(UILanguage.zhHans)
                    Text("English").tag(UILanguage.en)
                } label: {
                    DescribedLabel(
                        title: l10n.t("界面语言", "App Language"),
                        detail: l10n.t("菜单栏日期的语言在「菜单栏」中单独设置", "The menu bar date language is set in Menu Bar")
                    )
                }
                .pickerStyle(.menu)
            }

            SettingsSection(l10n.t("App 图标", "App Icon")) {
                LabeledContent {
                    HStack(spacing: 10) {
                        ForEach(AppIconStyle.allCases) { style in
                            AppIconOption(
                                style: style,
                                title: style.title(l10n: l10n),
                                isSelected: settings.appIconStyle == style
                            ) {
                                settings.appIconStyle = style
                            }
                        }
                    }
                } label: {
                    DescribedLabel(
                        title: l10n.t("图标样式", "Icon Style"),
                        detail: l10n.t("访达、程序坞和 ⌘Tab 里的图标会一起更换", "Changes the icon in Finder, the Dock and ⌘-Tab")
                    )
                }
                .settingsRowMinHeight()
            }

            SettingsSection(l10n.t("点击菜单栏时钟", "Clicking the Menu Bar Clock")) {
                Picker(selection: $settings.swapMouseButtons) {
                    Text(l10n.t("日历", "Calendar")).tag(false)
                    Text(l10n.t("世界时钟", "World Clock")).tag(true)
                } label: {
                    DescribedLabel(
                        title: l10n.t("左键打开", "Left-Click Opens"),
                        detail: settings.swapMouseButtons
                            ? l10n.t("右键打开日历与日程", "Right-click opens the calendar and agenda")
                            : l10n.t("右键打开世界时钟", "Right-click opens the world clock")
                    )
                }
                .pickerStyle(.segmented)
            }

            SettingsSection(l10n.t("复制时间", "Copy Time")) {
                Picker(selection: $settings.copyFormat) {
                    Text(l10n.t("与菜单栏一致", "Same as Menu Bar")).tag(CopyTimeFormat.menuBar)
                    Text(l10n.t("完整日期、时间与偏移", "Full Date, Time & Offset")).tag(CopyTimeFormat.full)
                    Text("ISO 8601").tag(CopyTimeFormat.iso8601)
                } label: {
                    DescribedLabel(
                        title: l10n.t("复制格式", "Copy Format"),
                        detail: l10n.t("世界时钟面板里的「复制」按钮使用这个格式", "Used by the Copy button in the world clock panel")
                    )
                }
                .pickerStyle(.menu)
            }

            SettingsSection(l10n.t("启动", "Startup")) {
                DescribedToggle(
                    title: l10n.t("登录时启动", "Launch at Login"),
                    detail: l10n.t("在后台启动并常驻菜单栏，不显示 Dock 图标", "Starts in the background and stays in the menu bar without a Dock icon"),
                    isOn: $settings.launchAtLogin
                )
            }
        }
        .settingsFormStyle()
    }
}

extension AppIconStyle {
    @MainActor
    func title(l10n: L10n) -> String {
        switch self {
        case .idea: return l10n.t("灵感时钟", "Idea Clock")
        case .minimal: return l10n.t("极简表盘", "Minimal")
        }
    }
}

/// One icon to pick: the icon with its name under it, outlined in the accent colour when chosen.
private struct AppIconOption: View {
    let style: AppIconStyle
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Group {
                    if let icon = AppIconManager.image(for: style) {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 64, height: 64)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
