import Cocoa
import SwiftUI

struct SettingsSearchField: View {
    let title: String
    @Binding var text: String
    var focusOnAppear = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button {
                focused = true
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .keyboardShortcut("f")
            .accessibilityLabel(title)
            .help(title)
            TextField(title, text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
            if !text.isEmpty {
                Button {
                    text = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .accessibilityLabel(L10n.text("Clear search"))
                .help(L10n.text("Clear search"))
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(focused ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: focused ? 2 : 1)
        }
        .onAppear { if focusOnAppear { focused = true } }
    }
}

struct SettingsSwitchRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

struct SettingsSliderRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $value, in: range, step: step)
        }
    }
}

/// Label on the leading edge, control on the trailing edge, matching System Settings. Controls
/// keep their intrinsic width so every row's control shares the same right edge as the sliders.
struct SettingsPickerRow<Content: View>: View {
    let title: String
    var maxControlWidth: CGFloat = 260
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 16)
            content()
                .frame(maxWidth: maxControlWidth, alignment: .trailing)
        }
    }
}
