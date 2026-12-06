# xclock

一个 macOS 菜单栏时钟：农历、二十四节气、中国法定节假日、世界时钟，以及当天和最近三天的日程与提醒事项。界面支持简体中文和英文，在 macOS 26 及以上使用 Liquid Glass 风格。

A macOS menu bar clock with the Chinese lunar calendar, solar terms, Chinese public holidays, a world clock, and your upcoming events and reminders. Simplified Chinese and English; Liquid Glass on macOS 26 and later.

## 功能

**菜单栏**
- 时间、日期、星期，可选显示秒和闪烁分隔符；24 小时制或上午 / 下午。
- 时区前缀：文字代码或胶囊标签（如「上海」「NYC」），切换时区后菜单栏跟着变。
- 今天有安排时显示一个圆点，颜色取自下一个日程的日历，有逾期提醒时变红。
- 日程即将开始时显示名称和倒计时；某个日程可以单独设为不在菜单栏提示。

**日历面板**（点菜单栏时钟打开）
- 月历，带农历日期、传统节日、二十四节气、「休 / 班」角标和下一个假期倒计时。
- 可选显示 ISO 8601 周数，每周从周一或周日开始。
- 最近三天的日程和提醒事项，可以直接勾选完成；没有安排的日子不显示。
- 按菜单栏所选时区换算日程时间。

**世界时钟面板**（另一个鼠标键打开，可在设置里互换）
- 收藏的时区一览，点一下就把它设为菜单栏时区。
- 一键复制当前时间，格式可选（与菜单栏一致、完整日期时间与偏移、ISO 8601）。

**设置**
- 侧栏分组和搜索，仿照系统设置的样式。
- 添加时区：覆盖全部 IANA 时区，可用中文、英文城市名、国家或时区 ID 搜索。
- 节假日数据可订阅 ICS 日历，也可以指定自己的 ICS 地址；订阅不可用时使用内置数据。

面板不会抢走当前应用的焦点：打开、点击、按 Esc 关闭都不会切换前台应用。

## 数据来源

| 内容 | 来源 |
| --- | --- |
| 日程与提醒事项 | 本机 EventKit，只在本机读取，不上传 |
| 农历日期 | 本机计算 |
| 二十四节气（1901–2100） | [香港天文台公历与农历日期对照表](https://www.hko.gov.hk/en/gts/time/conversion.htm)，内置为 `solar_terms.json` |
| 中国法定节假日 | 默认订阅 [lanceliao/china-holiday-calender](https://github.com/lanceliao/china-holiday-calender) 的 ICS，并内置 `china_holidays.json` 作为后备 |
| 时区城市名 | [Unicode CLDR](https://github.com/unicode-org/cldr-json) 与 macOS 自带的 IANA `zone.tab`，内置为 `timezone_names.json` |

## 系统要求

- macOS 15 或更高版本；Liquid Glass 外观需要 macOS 26 或更高版本。
- 编译需要 Xcode 26（macOS 26 SDK），Swift 6 工具链。

## 编译与运行

```bash
# 调试编译
swift build

# 运行测试
swift test

# 打包成 build/xclock.app（release 编译、拷贝图标、写入 Info.plist、ad-hoc 签名）
./scripts/build-app.sh
open build/xclock.app
```

xclock 是只在菜单栏的应用（`LSUIElement`），没有 Dock 图标；打开设置窗口时才会临时出现在 Dock 里。第一次在日历面板点「连接日历」「连接提醒事项」时，系统会请求访问权限。

`Package.swift` 给链接器传了 `-platform_version macos 15.0 26.0`：SwiftPM 默认把部署版本记成 SDK 版本，系统就会用 macOS 26 之前的旧外观绘制窗口。

## 更新内置数据

```bash
# 二十四节气：从香港天文台下载 1901–2100 年的对照表（缓存到指定目录）
python3 scripts/update-solar-terms.py <缓存目录>

# 时区城市名：从 Unicode CLDR 下载并重新生成（缓存到指定目录）
python3 scripts/update-timezone-names.py <缓存目录>
```

## 目录结构

```
Sources/xclock/
  App/         入口、菜单栏状态项、下拉玻璃面板
  Models/      设置、时区、日历与日程模型
  Services/    时钟、农历、节假日（含 ICS 解析）、EventKit、格式化、本地化
  Views/       日历面板、世界时钟面板、设置窗口
  Resources/   内置的节假日、节气、时区名数据
Tests/         单元测试
scripts/       打包与数据更新脚本
prototype/     界面原型和截图
```

## 许可证

[MIT](LICENSE)。内置的节气、时区名数据分别来自香港天文台和 Unicode CLDR，节假日数据来自上面列出的 ICS 项目，使用时请同时遵守各自的条款。
