import AppKit
import SwiftUI

/// Redesigned Right-Click World Clock Panel.
/// Intentionally avoids adjacent `.glassEffect` / `GlassEffectContainer` elements inside the
/// `DropdownGlassPanel` window so rows and buttons never melt together or double-stack glass:
/// the outer macOS 27 Window Liquid Glass serves as the single unified glass surface.
struct WorldClockPopoverView: View {
    let onSwitchToCalendar: () -> Void
    let onOpenSettings: (SettingsTab) -> Void
    let onQuit: () -> Void

    @State private var settings = AppSettings.shared
    @State private var clock = ClockEngine.shared
    @State private var showCopiedFeedback: Bool = false

    private var l10n: L10n { L10n(settings: settings) }
    private var activeZone: FavoriteTimezone { settings.activeTimezone }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            heroHeader
            Divider().opacity(0.32)
            favoritesListSection
            footerBar
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 328)
    }

    // MARK: - Borderless Optical Hero Clock Header

    private var heroHeader: some View {
        let now = clock.now
        let tz = activeZone.timeZone
        let isDay = MenuBarFormatter.isDaytime(in: tz, at: now)
        let today = SimpleDate.from(date: now, in: tz)
        let lunar = settings.showLunarCalendar
            ? LunarCalendarService.lunarInfo(for: today, includeSolarTerms: settings.showSolarTerms)
            : nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: isDay ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(isDay ? Color.orange : Color.indigo)

                Text(activeZone.displayName(isChinese: settings.isChineseUI))
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.15)
                    .lineLimit(1)

                Text(activeZone.alias)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )

                Spacer(minLength: 4)

                Text(activeZone.utcOffsetString(at: now))
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(
                    MenuBarFormatter.timeString(
                        for: now,
                        in: tz,
                        use24Hour: settings.use24Hour,
                        showAmPm: settings.showAmPm,
                        showSeconds: settings.showSeconds,
                        isChinese: settings.isChineseUI
                    )
                )
                .font(.system(size: 36, weight: .semibold))
                .tracking(-0.8)
                .monospacedDigit()

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(
                        settings.isChineseUI
                            ? "\(today.month)月\(today.day)日 \(MenuBarFormatter.weekdayLong(today.weekday, isChinese: true))"
                            : "\(MenuBarFormatter.weekdayLong(today.weekday, isChinese: false)), \(today.month)/\(today.day)"
                    )
                    .font(.system(size: 12, weight: .semibold))

                    if let lunar {
                        Text("\(lunar.ganZhiYear) \(lunar.monthName)\(lunar.dayName)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(MenuBarFormatter.relativeDayAndDiffLabel(for: activeZone, at: now, isChinese: settings.isChineseUI))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Control Center Round-Badge Timezone List (No Adjacent Glass Cards)

    private var favoritesListSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l10n.t("切换时区", "Time Zones"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(l10n.t("点击更新菜单栏", "Click to switch"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)

            if settings.favorites.count > 5 {
                ScrollView {
                    favoritesRows
                }
                .frame(maxHeight: 268)
                .scrollEdgeEffectStyleSoftIfAvailable()
            } else {
                favoritesRows
            }
        }
    }

    private var favoritesRows: some View {
        VStack(spacing: 4) {
            ForEach(settings.favorites) { zone in
                WorldClockRow(
                    zone: zone,
                    now: clock.minuteNow, // the rows show no seconds
                    isCurrent: zone.id == settings.activeTimezoneID,
                    settings: settings,
                    onSelect: {
                        HapticFeedback.tick()
                        settings.activeTimezoneID = zone.id
                        clock.refreshAndReschedule()
                    }
                )
            }
        }
    }

    // MARK: - Clean Rounded Action Bar (No Adjacent Glass Morphing)

    private var footerBar: some View {
        HStack(spacing: 6) {
            Button {
                onSwitchToCalendar()
            } label: {
                footerLabel(l10n.calendar, systemImage: "calendar", weight: .medium)
            }
            .buttonStyle(FlatRoundedPanelButtonStyle(variant: .secondary, horizontalPadding: 8))

            Button {
                copyActiveTime()
            } label: {
                footerLabel(
                    showCopiedFeedback ? l10n.copied : l10n.copy,
                    systemImage: showCopiedFeedback ? "checkmark" : "doc.on.doc",
                    weight: .medium
                )
            }
            .buttonStyle(FlatRoundedPanelButtonStyle(variant: .secondary, horizontalPadding: 8))

            Spacer(minLength: 0)

            Button {
                onOpenSettings(.timezones)
            } label: {
                footerLabel(l10n.t("设置…", "Settings"), systemImage: "gearshape", weight: .semibold)
            }
            .buttonStyle(FlatRoundedPanelButtonStyle(variant: .prominent, horizontalPadding: 8))

            Button {
                onQuit()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(FlatRoundedPanelButtonStyle(variant: .secondary, horizontalPadding: 8))
            .help(l10n.quit)
            .accessibilityLabel(l10n.quit)
        }
    }

    /// One line, never wrapped: English titles are wider than Chinese ones, and the bar is only 300 points.
    /// If a title still doesn't fit it shrinks a little rather than breaking onto a second line.
    private func footerLabel(_ title: String, systemImage: String, weight: Font.Weight) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.system(size: 12, weight: weight))
    }

    private func copyActiveTime() {
        let text = MenuBarFormatter.formattedCopyString(for: Date(), settings: settings)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        HapticFeedback.tick()
        showCopiedFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            showCopiedFeedback = false
        }
    }
}

// MARK: - Control Center Round-Badge Timezone Row

private struct WorldClockRow: View {
    let zone: FavoriteTimezone
    let now: Date
    let isCurrent: Bool
    let settings: AppSettings
    let onSelect: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isDay = MenuBarFormatter.isDaytime(in: zone.timeZone, at: now)

        Button(action: onSelect) {
            HStack(spacing: 10) {
                dayNightOrb(isDay: isDay)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(zone.shortCityName(isChinese: settings.isChineseUI))
                            .font(.system(size: 13.5, weight: .semibold))
                            .tracking(-0.15)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(zone.alias)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Text(MenuBarFormatter.relativeDayAndDiffLabel(for: zone, at: now, isChinese: settings.isChineseUI))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 1.5) {
                    Text(
                        MenuBarFormatter.timeString(
                            for: now,
                            in: zone.timeZone,
                            use24Hour: settings.use24Hour,
                            showAmPm: settings.showAmPm,
                            showSeconds: false,
                            isChinese: settings.isChineseUI
                        )
                    )
                    .font(.system(size: 16.5, weight: .semibold))
                    .tracking(-0.35)
                    .monospacedDigit()
                    .foregroundStyle(.primary)

                    Text(
                        MenuBarFormatter.dateSegmentString(
                            for: now,
                            in: zone.timeZone,
                            showMonthDay: true,
                            showWeekday: true,
                            isChinese: settings.isChineseUI
                        )
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(WorldClockRowButtonStyle(isCurrent: isCurrent, isHovered: isHovered))
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isSelected] : [])
    }

    private func dayNightOrb(isDay: Bool) -> some View {
        ZStack {
            Circle()
                .fill(orbBackground)
                .shadow(
                    color: isCurrent ? Color.accentColor.opacity(0.32) : .clear,
                    radius: 5,
                    x: 0,
                    y: 2
                )

            Image(systemName: isDay ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(orbForeground(isDay: isDay))
        }
        .frame(width: 28, height: 28)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isCurrent)
    }

    private var orbBackground: Color {
        if isCurrent {
            return Color.accentColor
        }
        return Color.primary.opacity(isHovered ? 0.105 : 0.065)
    }

    private func orbForeground(isDay: Bool) -> Color {
        if isCurrent {
            return Color.white
        }
        return isDay ? Color.orange : Color.indigo
    }
}

private struct WorldClockRowButtonStyle: ButtonStyle {
    let isCurrent: Bool
    let isHovered: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(backgroundColor(isPressed: configuration.isPressed)))
            .contentShape(shape)
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isCurrent)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if isPressed {
            return Color.primary.opacity(isCurrent ? 0.14 : 0.095)
        }
        if isCurrent {
            return Color.primary.opacity(isHovered ? 0.12 : 0.095)
        }
        if isHovered {
            return Color.primary.opacity(0.055)
        }
        return .clear
    }
}

// MARK: - Clean Non-Glass Rounded Footer Button

private struct FlatRoundedPanelButtonStyle: ButtonStyle {
    enum Variant {
        case secondary
        case prominent
    }

    var variant: Variant = .secondary
    var cornerRadius: CGFloat = 8
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 5.5

    func makeBody(configuration: Configuration) -> some View {
        FlatRoundedButtonLabel(
            configuration: configuration,
            variant: variant,
            cornerRadius: cornerRadius,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding
        )
    }
}

private struct FlatRoundedButtonLabel: View {
    let configuration: ButtonStyle.Configuration
    let variant: FlatRoundedPanelButtonStyle.Variant
    let cornerRadius: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        configuration.label
            .foregroundStyle(variant == .prominent ? Color.white : Color.primary)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(shape.fill(fillColor))
            .overlay(shape.strokeBorder(borderColor, lineWidth: 0.5))
            .contentShape(shape)
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }

    private var fillColor: Color {
        switch variant {
        case .prominent:
            return Color.accentColor.opacity(configuration.isPressed ? 0.80 : (isHovered ? 0.95 : 0.88))
        case .secondary:
            return Color.primary.opacity(configuration.isPressed ? 0.15 : (isHovered ? 0.11 : 0.07))
        }
    }

    private var borderColor: Color {
        switch variant {
        case .prominent:
            return Color.white.opacity(0.18)
        case .secondary:
            return Color.primary.opacity(isHovered ? 0.15 : 0.09)
        }
    }
}
