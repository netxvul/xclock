import AppKit
import SwiftUI

enum HapticFeedback {
    @MainActor
    static func tick() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

/// Tactile rounded-rectangle Liquid Glass button for menu bar dropdown panels & settings actions.
/// Renders true macOS 26/27 `.glassEffect` in a continuous rounded rectangle (not capsule),
/// with immediate pointer-down response and reduced-motion / reduced-transparency fallbacks.
struct RoundedDropdownButtonStyle: ButtonStyle {
    enum Variant {
        case secondary
        case prominent
        case subtle
    }

    var variant: Variant = .secondary
    var cornerRadius: CGFloat = 8
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 5.5

    func makeBody(configuration: Configuration) -> some View {
        RoundedDropdownButtonContent(
            configuration: configuration,
            variant: variant,
            cornerRadius: cornerRadius,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding
        )
    }
}

private struct RoundedDropdownButtonContent: View {
    let configuration: ButtonStyle.Configuration
    let variant: RoundedDropdownButtonStyle.Variant
    let cornerRadius: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var isEnabled

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var foregroundColor: Color {
        switch variant {
        case .prominent: return .white
        case .secondary: return .primary
        case .subtle: return isHovered ? .primary : .secondary
        }
    }

    var body: some View {
        styledLabel
            .contentShape(shape)
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    @ViewBuilder
    private var styledLabel: some View {
        let base = configuration.label
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)

        switch variant {
        case .subtle:
            base
                .background(
                    shape.fill(Color.primary.opacity(configuration.isPressed ? 0.14 : (isHovered ? 0.09 : 0.0)))
                )
        case .secondary:
            if #available(macOS 26.0, *), !reduceTransparency {
                base
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                base
                    .background(
                        shape.fill(
                            reduceTransparency
                                ? Color(nsColor: .controlBackgroundColor)
                                : Color.primary.opacity(configuration.isPressed ? 0.14 : (isHovered ? 0.11 : 0.075))
                        )
                    )
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6))
            }
        case .prominent:
            if #available(macOS 26.0, *), !reduceTransparency {
                base
                    .glassEffect(.regular.tint(.accentColor).interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                base
                    .background(
                        shape.fill(Color.accentColor.opacity(configuration.isPressed ? 0.80 : (isHovered ? 0.94 : 0.88)))
                    )
                    .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6))
            }
        }
    }
}

/// Plain non-glass subtle surface container (used where Liquid Glass is explicitly disabled,
/// e.g. the All / Events / Tasks filter strip).
private struct PlainSurfaceContainerModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape.fill(
                    reduceTransparency
                        ? Color(nsColor: .controlBackgroundColor)
                        : Color.primary.opacity(0.065)
                )
            )
            .overlay(
                shape.strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
            )
    }
}

/// Flat agenda row surface (events & tasks timeline). Rows sit directly on the panel's single
/// Liquid Glass surface, so they get no glass of their own: only a soft hover fill,
/// matching the world clock rows. Glass stays on controls (filter, buttons).
/// When a tint is given (the row's calendar or reminder list color), the hover fill uses it,
/// so each calendar and list highlights in its own color.
private struct AgendaRowSurfaceModifier: ViewModifier {
    var verticalPadding: CGFloat = 6
    var tint: Color? = nil
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        content
            .padding(.horizontal, 8)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isHovered ? hoverFill : Color.clear))
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }

    private var hoverFill: Color {
        guard let tint else { return Color.primary.opacity(0.055) }
        let base: Double = colorScheme == .dark ? 0.14 : 0.08
        return tint.opacity(contrast == .increased ? base + 0.06 : base)
    }
}

struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    @ViewBuilder
    func scrollEdgeEffectStyleSoftIfAvailable() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }

    func agendaRowSurface(verticalPadding: CGFloat = 6, tint: Color? = nil) -> some View {
        modifier(AgendaRowSurfaceModifier(verticalPadding: verticalPadding, tint: tint))
    }

    func plainSurfaceContainer(cornerRadius: CGFloat = 8) -> some View {
        modifier(PlainSurfaceContainerModifier(cornerRadius: cornerRadius))
    }

    func roundedDropdownButton(
        _ variant: RoundedDropdownButtonStyle.Variant = .secondary,
        cornerRadius: CGFloat = 8,
        horizontalPadding: CGFloat = 10,
        verticalPadding: CGFloat = 5.5
    ) -> some View {
        buttonStyle(
            RoundedDropdownButtonStyle(
                variant: variant,
                cornerRadius: cornerRadius,
                horizontalPadding: horizontalPadding,
                verticalPadding: verticalPadding
            )
        )
    }

    @ViewBuilder
    func liquidGlassCard(cornerRadius: CGFloat = 12, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: cornerRadius))
                } else {
                    self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: cornerRadius))
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
                } else {
                    self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
                }
            }
        } else {
            self
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(tint?.opacity(0.12) ?? Color.primary.opacity(0.05))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        }
    }
}
