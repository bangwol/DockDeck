import AppKit
import Foundation
import SwiftUI

enum UsageResetFormatter {
    static func compactString(
        for resetAt: Date?, now: Date = Date(), calendar: Calendar = .current,
        short: Bool = false
    ) -> String {
        guard let resetAt else { return "--" }
        let components = calendar.dateComponents([.month, .day, .hour, .minute], from: resetAt)
        guard let month = components.month, let day = components.day,
            let hour = components.hour, let minute = components.minute
        else { return "--" }

        let time = String(format: "%02d:%02d", hour, minute)
        if calendar.isDate(resetAt, inSameDayAs: now) { return time }
        return short ? "\(month)/\(day)" : "\(month)/\(day) \(time)"
    }

    static func helpText(for window: UsageWindow) -> String {
        let prefix = window.customLabel == "FBL" ? "Fable weekly limit" : window.label
        guard let resetsAt = window.resetsAt else { return "\(prefix) reset time unavailable" }
        return "\(prefix) resets \(resetsAt.formatted(date: .abbreviated, time: .shortened))"
    }
}

enum UsageResetPlacement: Equatable {
    case splitHeader
    case below
    case inline
    case hidden

    // Rows shorter than this cannot stack a label, a bar, and a reset line.
    static let stackedMinimumRowHeight: CGFloat = 24

    static func resolved(windowCount: Int, rowHeight: CGFloat) -> Self {
        if rowHeight < stackedMinimumRowHeight { return windowCount > 2 ? .hidden : .inline }
        return windowCount == 1 ? .splitHeader : .below
    }
}

struct UsagePace: Equatable {
    let expectedUsedPercent: Double
    let differenceFromEvenPace: Double

    func markerValue(for displayMode: UsageDisplayMode) -> Double {
        switch displayMode {
        case .used: expectedUsedPercent
        case .remaining: 100 - expectedUsedPercent
        }
    }

    var helpText: String {
        let expected = Int(expectedUsedPercent.rounded())
        let difference = Int(abs(differenceFromEvenPace).rounded())
        if difference <= 4 {
            return "Even-use guide: \(expected)% used expected now; usage is near pace"
        }
        let relation = differenceFromEvenPace > 0 ? "above" : "below"
        return "Even-use guide: \(expected)% used expected now; usage is "
            + "\(difference) points \(relation) pace"
    }

    static func calculate(for window: UsageWindow, now: Date = Date()) -> Self? {
        guard window.durationMinutes > 0, window.usedPercent.isFinite,
            let resetsAt = window.resetsAt
        else { return nil }
        let duration = TimeInterval(window.durationMinutes) * 60
        guard duration.isFinite, duration > 0,
            resetsAt.timeIntervalSinceReferenceDate.isFinite
        else { return nil }
        let startsAt = resetsAt.addingTimeInterval(-duration)
        guard now >= startsAt, now < resetsAt else { return nil }
        let elapsed = min(max(now.timeIntervalSince(startsAt) / duration, 0), 1)
        let expected = elapsed * 100
        return Self(
            expectedUsedPercent: expected,
            differenceFromEvenPace: window.usedPercent - expected)
    }
}

enum UsageProviderMarkAsset {
    static func resourceName(for providerID: UsageProviderID, dark: Bool) -> String? {
        switch providerID {
        case .codex:
            dark ? "OpenAI-Blossom-White" : "OpenAI-Blossom-Black"
        case .claude:
            "ClaudeIcon-Rounded"
        case .antigravity:
            nil
        }
    }

    static func image(for providerID: UsageProviderID, dark: Bool) -> NSImage? {
        guard let name = resourceName(for: providerID, dark: dark) else {
            return antigravityAppIcon
        }
        return images[name]
    }

    // DockDeck bundles no Antigravity mark: use the installed app's icon, else the letter mark.
    private static let antigravityAppIcon: NSImage? = NSWorkspace.shared
        .urlForApplication(withBundleIdentifier: "com.google.antigravity")
        .map { NSWorkspace.shared.icon(forFile: $0.path) }

    private static let images: [String: NSImage] = {
        let names = [
            "OpenAI-Blossom-White",
            "OpenAI-Blossom-Black",
            "ClaudeIcon-Rounded",
        ]
        return Dictionary(
            uniqueKeysWithValues: names.compactMap { name in
                guard
                    let url = AppResources.bundle.url(
                        forResource: name, withExtension: "svg", subdirectory: "ProviderMarks"),
                    let image = NSImage(contentsOf: url)
                else { return nil }
                return (name, image)
            })
    }()
}

enum UsageProviderMarkState: Equatable {
    case normal
    case muted
    case disconnected

    static func resolved(from freshness: UsageFreshness) -> Self {
        switch freshness {
        case .live:
            .normal
        case .loading, .stale:
            .muted
        case .signIn, .unavailable, .setupRequired:
            .disconnected
        }
    }
}

struct UsagePanelConfiguration: Equatable {
    let displayMode: UsageDisplayMode
    let fontName: String
    let fontSize: CGFloat
    let textColor: UsageTextColor
    let showsPace: Bool
    var layout = UsageLayout.rows

    static var current: UsagePanelConfiguration {
        UsagePanelConfiguration(
            displayMode: PanelSettings.usageDisplayMode,
            fontName: PanelSettings.usageFontName ?? TerminalTheme.defaultFontName,
            fontSize: PanelSettings.usageFontSize,
            textColor: PanelSettings.usageTextColor,
            showsPace: PanelSettings.usageShowsPace,
            layout: PanelSettings.usageLayout)
    }

    func meterHelp(for window: UsageWindow, pace: UsagePace?) -> String {
        "\(Int(displayMode.value(for: window).rounded()))% \(displayMode.title.lowercased()) · "
            + UsageResetFormatter.helpText(for: window)
            + (pace.map { " · \($0.helpText)" } ?? "")
    }

    func font(size: CGFloat? = nil, weight: Font.Weight) -> Font {
        let resolvedSize = size ?? fontSize
        if fontName == TerminalTheme.systemFontName {
            return .system(size: resolvedSize, weight: weight, design: .monospaced)
        }
        return .custom(fontName, size: resolvedSize).weight(weight)
    }
}

struct QuotaPanelView: View {
    @Environment(\.displayScale) private var displayScale
    @ObservedObject var store: UsageStore
    let theme: Theme
    let configuration: UsagePanelConfiguration

    var body: some View {
        GeometryReader { proxy in
            if configuration.layout == .columns {
                columns(in: proxy.size)
            } else {
                rows(in: proxy.size)
            }
        }
        .background(Color.black.opacity(0.001))
    }

    private func rows(in size: CGSize) -> some View {
        let compact = size.width < 240
        let rows = CGFloat(max(store.providers.count, 1))
        // The tallest a row can get. The roomier wide rhythm applies only while its rows
        // still hold a stacked label, bar, and reset line without shrinking the text.
        let rowHeight = (size.height - 6 - 2 * (rows - 1)) / rows
        let snug = compact || (size.height - 10 - 3 * (rows - 1)) / rows < 26
        return VStack(spacing: snug ? 2 : 3) {
            ForEach(store.providers) { provider in
                QuotaRow(
                    provider: provider,
                    theme: theme,
                    configuration: configuration,
                    compact: compact,
                    rowHeight: rowHeight)
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, snug ? 3 : 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // One column per provider. Columns align at the top so every mark sits on one line;
    // the block as a whole is centered in the panel.
    private func columns(in size: CGSize) -> some View {
        let providers = store.providers
        let column = UsageColumnMetrics(
            panelHeight: size.height, fontSize: configuration.fontSize, providers: providers)
        let divider = Color(configuration.textColor.color(for: theme)).opacity(0.14)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(providers) { provider in
                QuotaRow(
                    provider: provider,
                    theme: theme,
                    configuration: configuration,
                    compact: true,
                    rowHeight: size.height,
                    column: column)
                .padding(.horizontal, UsageColumnMetrics.horizontalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            HStack(spacing: 0) {
                ForEach(Array(providers.indices), id: \.self) { index in
                    if index > 0 { divider.frame(width: 1 / max(displayScale, 1)) }
                    Color.clear
                }
            }
            .padding(.vertical, 7)
        }
        .padding(.horizontal, UsageColumnMetrics.panelPadding)
        .padding(.vertical, UsageColumnMetrics.panelPadding)
    }
}

/// Sizes shared by every column, derived once per panel so the columns match.
struct UsageColumnMetrics: Equatable {
    static let panelPadding: CGFloat = 3
    static let horizontalPadding: CGFloat = 4
    static let headerHeight: CGFloat = 14
    static let markWidth: CGFloat = 12
    static let spacing: CGFloat = 2
    static let minimumBarWidth: CGFloat = 10

    /// The largest size at which the header and the longest column still fit the panel.
    let fontSizeLimit: CGFloat
    let fontSize: CGFloat
    /// Every column reserves the width of the longest name and of the longest label.
    let titles: [String]
    let labels: [String]

    init(panelHeight: CGFloat, fontSize: CGFloat, providers: [ProviderUsage]) {
        let windows = providers.flatMap { $0.windows.prefix(3) }
        let lines = CGFloat(max(providers.map { min($0.windows.count, 3) }.max() ?? 1, 1))
        let lineHeight = (panelHeight - Self.panelPadding * 2 - Self.headerHeight) / lines
            - Self.spacing
        // Whole points: SwiftUI rounds the size of a custom font.
        fontSizeLimit = max((lineHeight / 1.2).rounded(.down), 7)
        self.fontSize = min(max(fontSize - 1, 7), fontSizeLimit)
        titles = Set(providers.map(\.id.title)).sorted()
        labels = Set(windows.map(Self.label)).sorted()
    }

    /// Columns are narrow, so a two-part label such as "3P 5h" closes up to "3P5h".
    static func label(for window: UsageWindow) -> String {
        window.label.replacingOccurrences(of: " ", with: "")
    }

    /// Three characters beside a bar: a full 100 drops its percent sign, which leaves the
    /// bars a character longer.
    static func compactPercent(_ value: Int) -> String {
        value >= 100 ? "100" : "\(value)%"
    }
}

private extension View {
    /// Reserves the width of the widest of `texts` in the current font.
    func reservingWidth(for texts: [String], alignment: Alignment = .leading) -> some View {
        ZStack(alignment: alignment) {
            ForEach(texts, id: \.self) { Text($0).hidden() }
            self
        }
    }
}

private struct QuotaRow: View {
    @Environment(\.compactReadable) private var readable
    let provider: ProviderUsage
    let theme: Theme
    let configuration: UsagePanelConfiguration
    let compact: Bool
    let rowHeight: CGFloat
    var column: UsageColumnMetrics?

    var body: some View {
        Group {
            if let column {
                columnBody(column)
            } else {
                rowBody
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private func columnBody(_ column: UsageColumnMetrics) -> some View {
        let windows = Array(provider.windows.prefix(3))
        let size = min(
            CompactReadability.size(column.fontSize, enabled: readable), column.fontSizeLimit)
        let mark = UsageProviderMark(
            provider: provider,
            theme: theme,
            fallbackColor: providerColor,
            compact: true,
            scale: 0.75)
            .frame(width: UsageColumnMetrics.markWidth, height: UsageColumnMetrics.headerHeight)
            .help(providerHelp)
        VStack(alignment: .leading, spacing: UsageColumnMetrics.spacing) {
            // Every column measures the same reserved widths, so all of them make the same
            // choice: names everywhere or nowhere, and likewise the bars below.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    mark
                    Text(provider.id.title)
                        .foregroundStyle(providerColor.opacity(0.72))
                        .reservingWidth(for: column.titles)
                }
                mark
            }
            if windows.isEmpty {
                Text(provider.freshness.label ?? "WAITING")
                    .foregroundStyle(providerColor)
                    .minimumScaleFactor(0.75)
            } else {
                ForEach(windows) { window in
                    ViewThatFits(in: .horizontal) {
                        columnLine(window, labels: column.labels, showsBar: true)
                        columnLine(window, labels: column.labels, showsBar: false)
                    }
                }
                .font(configuration.font(size: size, weight: .medium))
            }
        }
        .font(configuration.font(size: size, weight: .semibold))
        .lineLimit(1)
    }

    private func columnLine(_ window: UsageWindow, labels: [String], showsBar: Bool) -> some View {
        let pace = usagePace(for: window)
        let value = configuration.displayMode.value(for: window)
        let label = Text(UsageColumnMetrics.label(for: window))
            .foregroundColor(baseColor.opacity(0.72))
            .reservingWidth(for: labels)
        let percent = Int(value.rounded())
        return HStack(spacing: 3) {
            if showsBar {
                // Label and value keep their reserved widths, so every bar in the panel
                // has the same length. A stack would otherwise offer the label an equal
                // share with the bar and truncate it.
                label.fixedSize()
                MeterBar(
                    value: value,
                    paceValue: pace?.markerValue(for: configuration.displayMode),
                    baseColor: baseColor,
                    meterColor: meterColor(for: window))
                    .frame(
                        minWidth: UsageColumnMetrics.minimumBarWidth,
                        idealWidth: UsageColumnMetrics.minimumBarWidth, maxWidth: .infinity)
                Text(UsageColumnMetrics.compactPercent(percent))
                    .foregroundColor(meterColor(for: window))
                    .reservingWidth(for: ["100", "88%"], alignment: .trailing)
                    .fixedSize()
            } else {
                label.frame(maxWidth: .infinity, alignment: .leading)
                Text("\(percent)%")
                    .foregroundColor(meterColor(for: window))
                    .fixedSize()
            }
        }
        .help(configuration.meterHelp(for: window, pace: pace))
    }

    @ViewBuilder
    private var rowBody: some View {
        let windows = Array(provider.windows.prefix(3))
        let spacing: CGFloat = compact ? 4 : 6
        let resetPlacement = UsageResetPlacement.resolved(
            windowCount: windows.count, rowHeight: rowHeight)
        // Three providers leave rows shorter than a full-size mark; a shrunken mark may
        // still reach into the gap between rows.
        let markBox: CGFloat = compact ? 22 : 24
        let markScale = min(max(rowHeight + 2.5, 1) / markBox, 1)

        HStack(alignment: .center, spacing: spacing) {
            UsageProviderMark(
                provider: provider,
                theme: theme,
                fallbackColor: providerColor,
                compact: compact,
                scale: markScale)
                .frame(
                    width: (compact ? 26 : 32) * markScale, height: min(rowHeight, markBox))
                .help(providerHelp)

            if windows.isEmpty {
                Text(provider.freshness.label ?? "WAITING")
                    .font(
                        configuration.font(
                            size: CompactReadability.size(max(configuration.fontSize - 1, 7), enabled: readable), weight: .semibold))
                    .foregroundStyle(providerColor)
                    .lineLimit(1)
                    .minimumScaleFactor(readable ? 1 : 0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: spacing) {
                    ForEach(windows) { window in
                        let pace = usagePace(for: window)
                        UsageMeter(
                            window: window,
                            configuration: configuration,
                            baseColor: baseColor,
                            meterColor: meterColor(for: window),
                            dense: windows.count > 2,
                            resetPlacement: resetPlacement,
                            // Label line plus bar must fit the row.
                            labelSizeLimit: max(rowHeight - 5.5, 7),
                            columnSpacing: spacing,
                            pace: pace)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var baseColor: Color {
        Color(configuration.textColor.color(for: theme))
    }

    private var accessibilityLabel: String {
        let status = provider.freshness.label.map { ", \($0)" } ?? ""
        guard !provider.windows.isEmpty else {
            return "\(provider.name)\(status), \(provider.detail ?? "waiting")"
        }
        let description = configuration.displayMode.accessibilityDescription
        let windows = provider.windows.map {
            let pace = usagePace(for: $0).map { ", \($0.helpText)" } ?? ""
            return "\($0.label) \(Int(configuration.displayMode.value(for: $0).rounded())) "
                + "percent \(description), \(UsageResetFormatter.helpText(for: $0))\(pace)"
        }.joined(separator: ", ")
        return "\(provider.name)\(status), \(windows)"
    }

    private var providerHelp: String {
        [provider.freshness.label, provider.detail ?? provider.name]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var providerColor: Color {
        switch provider.freshness {
        case .live:
            baseColor
        case .loading, .stale, .signIn, .unavailable, .setupRequired:
            Color(nsColor: .secondaryLabelColor)
        }
    }

    private func meterColor(for window: UsageWindow) -> Color {
        usageMeterColor(for: window, normal: baseColor)
    }

    private func usagePace(for window: UsageWindow) -> UsagePace? {
        guard configuration.showsPace, provider.freshness == .live else { return nil }
        return UsagePace.calculate(for: window)
    }
}

private struct UsageProviderMark: View {
    let provider: ProviderUsage
    let theme: Theme
    let fallbackColor: Color
    let compact: Bool
    let scale: CGFloat

    var body: some View {
        ZStack {
            Group {
                if let image = UsageProviderMarkAsset.image(
                    for: provider.id, dark: theme.isDark)
                {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    Text(String(provider.name.prefix(1)))
                        .font(.system(size: markSize - 2, weight: .bold, design: .rounded))
                        .foregroundStyle(fallbackColor)
                }
            }
            .frame(width: markSize, height: markSize)
            .frame(maxWidth: .infinity, alignment: .center)
            .saturation(markState == .normal ? 1 : 0)
            .opacity(markOpacity)

            if markState == .disconnected {
                Capsule()
                    .fill(Color(nsColor: .secondaryLabelColor).opacity(0.9))
                    .frame(width: markSize + 4, height: 1.5)
                    .rotationEffect(.degrees(-45))
            }
        }
        .frame(height: markSize)
        .accessibilityHidden(true)
    }

    private var markSize: CGFloat {
        switch provider.id {
        case .codex:
            (compact ? 22 : 24) * scale
        case .claude, .antigravity:
            (compact ? 16 : 18) * scale
        }
    }

    private var markState: UsageProviderMarkState {
        UsageProviderMarkState.resolved(from: provider.freshness)
    }

    private var markOpacity: Double {
        switch markState {
        case .normal: 1
        case .muted: 0.55
        case .disconnected: 0.3
        }
    }
}

private struct UsageMeter: View {
    @Environment(\.compactReadable) private var readable
    let window: UsageWindow
    let configuration: UsagePanelConfiguration
    let baseColor: Color
    let meterColor: Color
    let dense: Bool
    let resetPlacement: UsageResetPlacement
    let labelSizeLimit: CGFloat
    let columnSpacing: CGFloat
    let pace: UsagePace?

    var body: some View {
        let label = MeterLabel(
            window: window,
            configuration: configuration,
            baseColor: baseColor,
            meterColor: meterColor,
            dense: dense,
            sizeLimit: labelSizeLimit,
            pace: pace)
        VStack(spacing: resetPlacement == .splitHeader ? 2 : 1) {
            if resetPlacement == .splitHeader && !readable {
                HStack(alignment: .firstTextBaseline, spacing: columnSpacing) {
                    label
                        .frame(maxWidth: .infinity, alignment: .center)
                    ResetLabel(
                        window: window,
                        configuration: configuration,
                        baseColor: baseColor,
                        dense: dense,
                        placement: resetPlacement)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else if resetPlacement == .inline || resetPlacement == .hidden {
                // Short rows read as left-aligned clusters: label, then its reset if it fits.
                Group {
                    if resetPlacement == .inline && !readable && window.resetsAt != nil {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                label
                                ResetLabel(
                                    window: window,
                                    configuration: configuration,
                                    baseColor: baseColor,
                                    dense: true,
                                    placement: resetPlacement)
                            }
                            label
                        }
                    } else {
                        label
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                label
            }
            MeterBar(
                value: configuration.displayMode.value(for: window),
                paceValue: pace?.markerValue(for: configuration.displayMode),
                baseColor: baseColor,
                meterColor: meterColor)
            if resetPlacement == .below && !readable {
                ResetLabel(
                    window: window,
                    configuration: configuration,
                    baseColor: baseColor,
                    dense: dense,
                    placement: resetPlacement)
            }
        }
    }
}

private struct MeterLabel: View {
    @Environment(\.compactReadable) private var readable
    let window: UsageWindow
    let configuration: UsagePanelConfiguration
    let baseColor: Color
    let meterColor: Color
    let dense: Bool
    let sizeLimit: CGFloat
    let pace: UsagePace?

    var body: some View {
        let value = Int(configuration.displayMode.value(for: window).rounded())
        let size = CompactReadability.size(
            max(configuration.fontSize - (dense ? 0.5 : 0), 7), enabled: readable)
        (Text(window.label).foregroundColor(baseColor.opacity(0.72))
            + Text(" \(value)%").foregroundColor(meterColor))
            .font(configuration.font(size: min(size, sizeLimit), weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(readable ? 1 : 0.68)
            .help(configuration.meterHelp(for: window, pace: pace))
    }
}

private struct ResetLabel: View {
    let window: UsageWindow
    let configuration: UsagePanelConfiguration
    let baseColor: Color
    let dense: Bool
    let placement: UsageResetPlacement

    var body: some View {
        HStack(spacing: 1.5) {
            if !dense {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: max(fontSize - 0.5, 6), weight: .semibold))
            }
            Text(
                UsageResetFormatter.compactString(
                    for: window.resetsAt, short: placement == .inline))
                .font(configuration.font(size: fontSize, weight: .medium))
                .monospacedDigit()
        }
        .foregroundStyle(baseColor.opacity(window.resetsAt == nil ? 0.38 : 0.82))
        .lineLimit(1)
        .minimumScaleFactor(dense ? 0.75 : 0.82)
        .help(UsageResetFormatter.helpText(for: window))
    }

    private var fontSize: CGFloat {
        if placement == .splitHeader {
            return min(max(configuration.fontSize - 1, 8.5), 10)
        }
        return min(max(configuration.fontSize - (dense ? 2 : 1.5), dense ? 7.5 : 8.25), 9)
    }
}

private struct MeterBar: View {
    let value: Double
    let paceValue: Double?
    let baseColor: Color
    let meterColor: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(baseColor.opacity(0.14))
                Capsule()
                    .fill(meterColor)
                    .frame(width: proxy.size.width * min(max(value / 100, 0), 1))
                if let paceValue {
                    Capsule()
                        .fill(Color(nsColor: .labelColor).opacity(0.9))
                        .frame(width: 1, height: 4)
                        .offset(
                            x: min(
                                max(proxy.size.width * paceValue / 100 - 0.5, 0),
                                max(proxy.size.width - 1, 0)))
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: 2.5)
    }
}

func usageMeterColor(for window: UsageWindow, normal: Color) -> Color {
    if window.remainingPercent < 20 { return .red }
    if window.remainingPercent <= 50 { return .orange }
    return normal
}
