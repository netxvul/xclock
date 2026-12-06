import SwiftUI

/// A switch row: the name with its help under it on the left, the switch on the right,
/// as in the Kex settings window.
struct DescribedToggle: View {
    let title: String
    var detail: String? = nil
    var tag: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        LabeledContent {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.settingsSwitch)
                .labelsHidden()
        } label: {
            DescribedLabel(title: title, detail: detail, tag: tag)
        }
        .settingsRowMinHeight()
    }
}

/// A row's label: the name with an optional tag, the help under it.
struct DescribedLabel: View {
    let title: String
    var detail: String? = nil
    var tag: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                if let tag { TonePill(text: tag, tone: .plain) }
            }
            .frame(minHeight: 22)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The system switch, which assistive technology can also press: the switch inside a grouped form
/// reports an accessibility press as handled and leaves the value alone, so the press goes through
/// the same binding as a click. Taken from the Kex settings window.
struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { SettingsSwitch(configuration: configuration) }

    private struct SettingsSwitch: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
                .accessibilityAction(.default) { if isEnabled { configuration.isOn.toggle() } }
        }
    }
}

extension ToggleStyle where Self == SettingsSwitchStyle {
    static var settingsSwitch: SettingsSwitchStyle { SettingsSwitchStyle() }
}
