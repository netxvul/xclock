//
//  SettingsChrome.swift
//  xclock
//
//  The settings window's shared look, following the Kex settings window:
//  page tiles, the page header, section titles, row labels, pills and the form style.
//

import AppKit
import SwiftUI

// MARK: - Colours

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// A colour with its own value in light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    /// The pale accent behind an accent tag.
    static let settingsFlash = Color(light: 0xD6E6FB, dark: 0x23395A)
    static let settingsWarn = Color(light: 0x8A5300, dark: 0xF2B661)
    static let settingsWarnFill = Color(light: 0xFFF3DC, dark: 0x3A2D17)
    /// The middle grey: page descriptions, plain pills and values.
    static let settingsText2 = Color(light: 0x55555B, dark: 0xB9B9C0)
    static let settingsError = Color(light: 0xB3261E, dark: 0xFF8A80)
    static let settingsErrorFill = Color(light: 0xFCE9E7, dark: 0x3B1F1D)
    static let settingsOK = Color(light: 0x1F7A3A, dark: 0x7FD69A)
    static let settingsOKFill = Color(light: 0xE3F4E8, dark: 0x1E3324)
}

// MARK: - Tiles

/// A coloured square with a white SF Symbol, the way System Settings draws its sidebar.
struct SettingsIconTile: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 20
    var corner: CGFloat? = nil

    var body: some View {
        let radius = corner ?? size * 0.25
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(tint)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
            )
            .frame(width: size, height: size)
            .overlay(
                // Sized by frame: a sidebar row enlarges a symbol sized by font until it fills the tile.
                Image(systemName: systemImage)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
                    .frame(width: size * 0.6, height: size * 0.6)
            )
            .accessibilityHidden(true)
    }
}

/// A page's tile.
struct PageTile: View {
    let tab: SettingsTab
    var size: CGFloat = 20
    var corner: CGFloat = 5

    var body: some View {
        SettingsIconTile(systemImage: tab.systemImage, tint: tab.tint, size: size, corner: corner)
    }
}

/// xclock's mark at the top of the sidebar: a clock face on the app's tile.
struct XClockLogo: View {
    var size: CGFloat = 34
    @State private var settings = AppSettings.shared

    var body: some View {
        if let icon = AppIconManager.image(for: settings.appIconStyle) {
            // The icon file leaves a transparent margin around the shape (824 of 1024 px), so draw it larger
            // to make the visible shape `size` wide.
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size * 1.24, height: size * 1.24)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            drawnLogo
        }
    }

    private var drawnLogo: some View {
        RoundedRectangle(cornerRadius: size * 0.265, style: .continuous)
            .fill(SettingsTab.about.tint)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.265, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
            )
            .frame(width: size, height: size)
            .overlay {
                Canvas { context, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize)
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    let radius = rect.width / 2
                    context.stroke(
                        Path(ellipseIn: rect.insetBy(dx: 1, dy: 1)),
                        with: .color(.white),
                        lineWidth: rect.width * 0.1
                    )
                    var hands = Path()
                    hands.move(to: center)
                    hands.addLine(to: CGPoint(x: center.x, y: center.y - radius * 0.58))
                    hands.move(to: center)
                    hands.addLine(to: CGPoint(x: center.x + radius * 0.42, y: center.y + radius * 0.18))
                    context.stroke(hands, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: rect.width * 0.1, lineCap: .round))
                }
                .frame(width: size * 0.6, height: size * 0.6)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Page header and section titles

/// The header every page opens with. Put it first in the page's `Form`: a section of its own, with no rows.
struct SettingsPaneHeader: View {
    let tab: SettingsTab
    @State private var settings = AppSettings.shared

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Section {
            EmptyView()
        } header: {
            HStack(alignment: .top, spacing: 12) {
                if tab == .about {
                    XClockLogo(size: 44)
                } else {
                    PageTile(tab: tab, size: 44, corner: 11)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(tab.title(l10n: l10n))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(tab.summary(l10n: l10n))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.settingsText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .textCase(nil)
            .padding(.bottom, 14)
            // A section header sits about 10 points inside the cards below it.
            .padding(.horizontal, -10)
        }
    }
}

/// A section title with its note beside it. The styling is explicit because a `Form` shows the
/// header right after an empty section small and grey otherwise.
struct SettingsSectionTitle: View {
    let title: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
            if let note { Text(note).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
        .textCase(nil)
        .padding(.top, 6)
    }
}

// MARK: - Pills

/// A short status capsule in a colour that means something.
struct TonePill: View {
    enum Tone { case plain, accent, ok, warn, err }
    let text: String
    let tone: Tone

    private var color: Color {
        switch tone {
        case .plain: .settingsText2
        case .accent: .accentColor
        case .ok: .settingsOK
        case .warn: .settingsWarn
        case .err: .settingsError
        }
    }

    private var fill: Color {
        switch tone {
        case .plain: Color.primary.opacity(0.07)
        case .accent: Color.accentColor.opacity(0.15)
        case .ok: .settingsOKFill
        case .warn: .settingsWarnFill
        case .err: .settingsErrorFill
        }
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(fill, in: Capsule())
    }
}

// MARK: - Form style

extension View {
    /// What every settings page's `Form` ends with, so the window's glass shows through.
    func settingsFormStyle() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)
            .contentMargins(.bottom, 20, for: .scrollContent)
            .scrollEdgeEffectStyleSoftIfAvailable()
    }

    /// Liquid Glass in a shape, or a material.
    @ViewBuilder func settingsGlass(in shape: some Shape, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    /// A row's least height. A form adds 10 points above and below, which makes 44 for a row with one line.
    func settingsRowMinHeight() -> some View { frame(minHeight: 24) }
}

// MARK: - Sections

/// A titled card of rows: the title in the page's style above it, an optional note under it.
struct SettingsSection<Content: View, Footer: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        Section {
            content()
        } header: {
            SettingsSectionTitle(title: title, note: note)
        } footer: {
            footer()
        }
    }
}

extension SettingsSection where Footer == EmptyView {
    init(_ title: String, note: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, note: note, content: content, footer: { EmptyView() })
    }
}
