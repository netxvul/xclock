import Foundation

/// Lightweight runtime localization helper so switching app language updates all SwiftUI views immediately.
@MainActor
struct L10n {
    let zh: Bool

    init(settings: AppSettings) {
        self.zh = settings.isChineseUI
    }

    init(isChinese: Bool) {
        self.zh = isChinese
    }

    func t(_ chinese: String, _ english: String) -> String {
        zh ? chinese : english
    }

    // MARK: - Settings Tabs
    var settingsTitle: String { t("设置", "Settings") }
    var tabMenuBar: String { t("菜单栏", "Menu Bar") }
    var tabCalendar: String { t("日历", "Calendar") }
    var tabEvents: String { t("日程与提醒", "Events & Reminders") }
    var tabTimezones: String { t("时区", "Time Zones") }
    var tabGeneral: String { t("通用", "General") }
    var tabAbout: String { t("关于", "About") }

    // MARK: - Common Actions
    var done: String { t("完成", "Done") }
    var add: String { t("添加", "Add") }
    var added: String { t("已添加", "Added") }
    var copy: String { t("复制", "Copy") }
    var copied: String { t("已复制", "Copied") }
    var today: String { t("今", "Today") }
    var quit: String { t("退出", "Quit") }
    var openSettings: String { t("设置…", "Settings…") }
    var worldClock: String { t("世界时钟", "World Clock") }
    var calendar: String { t("日历", "Calendar") }
    var joinMeeting: String { t("入会", "Join") }
    var allDay: String { t("全天", "All Day") }
}
