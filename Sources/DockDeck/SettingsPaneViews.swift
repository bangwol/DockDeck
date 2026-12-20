import Cocoa
import SwiftUI
import UniformTypeIdentifiers

enum DeckModuleDragPayload {
    static let contentType = UTType.utf8PlainText

    private static let prefix = "dockdeck-module:"

    static func itemProvider(for module: PanelModuleID) -> NSItemProvider {
        NSItemProvider(object: "\(prefix)\(module.rawValue)" as NSString)
    }

    static func moduleID(from text: String) -> PanelModuleID? {
        guard text.hasPrefix(prefix) else { return nil }
        let module = PanelModuleID(rawValue: String(text.dropFirst(prefix.count)))
        return PanelModuleRegistry.definition(for: module) == nil ? nil : module
    }

    static func load(from provider: NSItemProvider, perform: @escaping (PanelModuleID) -> Void) {
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let text = object as? NSString, let module = moduleID(from: text as String) else { return }
            DispatchQueue.main.async { perform(module) }
        }
    }
}

struct DecksSettingsView: View {
    @ObservedObject var model: SettingsPanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var moduleRelocation

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        if let app = NSApp.delegate as? AppDelegate {
                            Button {
                                model.showsDeckProfiles.toggle()
                            } label: {
                                Label(L10n.text("Deck Profiles"), systemImage: model.showsDeckProfiles
                                    ? "chevron.down" : "chevron.right")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityValue(L10n.text(model.showsDeckProfiles ? "Expanded" : "Collapsed"))
                            if let error = app.deckProfiles.loadError, !model.showsDeckProfiles {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                                    .accessibilityLabel(error).help(error)
                            }
                        }
                        Spacer()
                        Button(action: model.swapDecks) {
                            Label(L10n.text("Swap Left and Right Decks"), systemImage: "arrow.left.arrow.right")
                        }
                        .buttonStyle(.bordered)
                    }
                    if model.showsDeckProfiles, let app = NSApp.delegate as? AppDelegate {
                        DeckProfileControls(store: app.deckProfiles)
                    }
                    DeckAutoSlideControls(model: model)
                    HStack(alignment: .top, spacing: 14) {
                        DeckPreviewCard(side: .left, model: model, namespace: moduleRelocation)
                        DeckPreviewCard(side: .right, model: model, namespace: moduleRelocation)
                    }
                    InactiveModulesCard(model: model, namespace: moduleRelocation)
                }
                .padding(24)
                .id("deckControls")
                .animation(relocationAnimation, value: model.values.deckConfiguration)
            }
            .onChange(of: model.showsDeckProfiles) { expanded in
                if expanded { proxy.scrollTo("deckControls", anchor: .top) }
            }
        }
    }

    private var relocationAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.28)
    }
}

private struct DeckAutoSlideControls: View {
    @ObservedObject var model: SettingsPanelModel

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Label(L10n.text("Automatic Slide"), systemImage: "play.square.stack")
                        .font(.headline)
                    Spacer()
                    Button(L10n.text("5s")) { model.setAutoSlideInterval(5) }
                    Button(L10n.text("10s")) { model.setAutoSlideInterval(10) }
                    HStack(spacing: 4) {
                        TextField(L10n.text("Seconds"), value: interval, format: .number)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 42)
                        Text(L10n.text("sec"))
                            .foregroundStyle(.secondary)
                        Stepper(L10n.text("Auto-slide interval"), value: interval, in: intervalRange)
                            .labelsHidden()
                    }
                }
                Text(L10n.text("Check Auto for at least two modules in one deck. Selecting an unchecked module pauses that deck."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(6)
        }
    }

    private var intervalRange: ClosedRange<Int> {
        Int(DeckAutoSlideSettings.minimumInterval)...Int(DeckAutoSlideSettings.maximumInterval)
    }

    private var interval: Binding<Int> {
        Binding(
            get: { Int(model.values.deckAutoSlide.interval) },
            set: { model.setAutoSlideInterval(TimeInterval($0)) })
    }
}

private struct DeckPreviewCard: View {
    let side: PanelSide
    @ObservedObject var model: SettingsPanelModel
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDropTarget = false

    var body: some View {
        let definitions = model.enabledModuleDefinitions(on: side)
        let autoCount = model.autoSlideModules(on: side).count
        return GroupBox {
            VStack(spacing: 6) {
                if definitions.isEmpty {
                    EmptyDeckDropZone(
                        isTargeted: isDropTarget,
                        targetAnimation: targetAnimation)
                } else {
                    HStack(spacing: 8) {
                        Text(L10n.text("Module"))
                        Spacer()
                        Text(L10n.text("Auto")).frame(width: 36)
                        Text(L10n.text("Show")).frame(width: 36)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)

                    ForEach(definitions) { definition in
                        DeckModuleCard(
                            definition: definition,
                            side: side,
                            model: model,
                            namespace: namespace)
                    }
                }
            }
            .animation(relocationAnimation, value: definitions.map(\.id))
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .top)
        } label: {
            HStack(spacing: 6) {
                Label(L10n.text(side == .left ? "Left Deck" : "Right Deck"),
                    systemImage: side == .left ? "rectangle.lefthalf.filled" : "rectangle.righthalf.filled")
                    .font(.headline)
                Text("\(definitions.count)").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                if autoCount == 1 {
                    Label(L10n.text("Auto needs one more"), systemImage: "exclamationmark.circle")
                        .font(.caption).foregroundStyle(.orange)
                } else if autoCount > 1 {
                    Label(String(format: L10n.text("%d selected for Auto"), autoCount), systemImage: "repeat")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(isDropTarget ? 1.008 : 1)
        .animation(targetAnimation, value: isDropTarget)
        .onDrop(
            of: [DeckModuleDragPayload.contentType],
            delegate: DeckModuleDropDelegate(isTargeted: $isDropTarget, animation: relocationAnimation) {
                model.dropModule($0, on: side, onto: nil)
            })
    }

    private var relocationAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    private var targetAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.12)
    }
}

private struct EmptyDeckDropZone: View {
    let isTargeted: Bool
    let targetAnimation: Animation?

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: "square.and.arrow.down")
                .font(.title3)
            Text(L10n.text("Drop modules here"))
                .font(.callout.weight(.medium))
            Text(L10n.text("This side stays hidden while empty."))
                .font(.caption)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 74)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(
                    isTargeted
                        ? Color.accentColor.opacity(0.12)
                        : Color.primary.opacity(0.025)))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: isTargeted ? 1.5 : 1, dash: [5, 4])))
        .animation(targetAnimation, value: isTargeted)
        .accessibilityElement(children: .combine)
    }
}

private struct InactiveModulesCard: View {
    @ObservedObject var model: SettingsPanelModel
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDropTarget = false

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
    ]

    var body: some View {
        let definitions = model.inactiveModuleDefinitions
        return GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Drag a module into either deck. Show adds it to the shorter deck, or to the left if tied."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if definitions.isEmpty {
                    VStack(spacing: 5) {
                        Image(systemName: "checkmark.circle")
                            .font(.title3)
                        Text(L10n.text("All modules are active"))
                            .font(.callout.weight(.medium))
                        Text(L10n.text("Drop a deck card here to hide it."))
                            .font(.caption)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 70)
                } else {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(definitions) { definition in
                            InactiveDeckModuleCard(
                                definition: definition,
                                model: model,
                                namespace: namespace)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            .animation(relocationAnimation, value: definitions.map(\.id))
        } label: {
            HStack(spacing: 6) {
                Label(L10n.text("Inactive Modules"), systemImage: "archivebox").font(.headline)
                Text("\(definitions.count)").monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .scaleEffect(isDropTarget ? 1.004 : 1)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    isDropTarget ? Color.accentColor : .clear,
                    lineWidth: isDropTarget ? 1.5 : 0))
        .animation(targetAnimation, value: isDropTarget)
        .onDrop(
            of: [DeckModuleDragPayload.contentType],
            delegate: DeckModuleDropDelegate(isTargeted: $isDropTarget, animation: relocationAnimation) {
                model.setEnabled(false, for: $0)
            })
    }

    private var relocationAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.28)
    }

    private var targetAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.12)
    }
}

private struct DeckModuleLabel: View {
    let definition: PanelModuleDefinition
    let model: SettingsPanelModel

    var body: some View {
        let enabled = model.isEnabled(definition.id)
        let configure = String(format: L10n.text("Configure %@…"), definition.displayTitle)
        Image(systemName: "line.3.horizontal")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(width: 18, height: 28)
            .contentShape(Rectangle())
            .onDrag {
                DeckModuleDragPayload.itemProvider(for: definition.id)
            } preview: {
                DeckModuleDragPreview(definition: definition, isEnabled: enabled)
            }
            .accessibilityLabel(String(format: L10n.text("Drag %@"), definition.displayTitle))
            .help(L10n.text("Drag to reorder, move or hide this module."))
        Button {
            if let pane = definition.settingsPane { model.selectPane(pane) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: definition.symbolName)
                    .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(definition.displayTitle)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(definition.displaySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .allowsTightening(true)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(definition.settingsPane == nil)
        .accessibilityLabel(configure)
        .help(configure)
    }
}

private struct InactiveDeckModuleCard: View {
    let definition: PanelModuleDefinition
    @ObservedObject var model: SettingsPanelModel
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            DeckModuleLabel(definition: definition, model: model)
            Toggle(
                String(format: L10n.text("Show %@"), definition.displayTitle),
                isOn: Binding(
                    get: { false },
                    set: { enabled in
                        guard enabled else { return }
                        withAnimation(relocationAnimation) {
                            model.setEnabled(true, for: definition.id)
                        }
                    }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .frame(width: 36)
                .help(L10n.text("Show in the Deck with fewer active modules"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72)))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1))
        .matchedGeometryEffect(id: definition.id, in: namespace)
        .transition(.scale(scale: 0.97).combined(with: .opacity))
        .contentShape(Rectangle())
        .contextMenu {
            if let pane = definition.settingsPane {
                Button(String(format: L10n.text("Configure %@…"), definition.displayTitle)) { model.selectPane(pane) }
                Divider()
            }
            Button(L10n.text("Show in Left Deck")) {
                withAnimation(relocationAnimation) {
                    model.activateModule(definition.id, on: .left)
                }
            }
            Button(L10n.text("Show in Right Deck")) {
                withAnimation(relocationAnimation) {
                    model.activateModule(definition.id, on: .right)
                }
            }
        }
        .accessibilityAction(named: Text(L10n.text("Show in Left Deck"))) {
            withAnimation(relocationAnimation) {
                model.activateModule(definition.id, on: .left)
            }
        }
        .accessibilityAction(named: Text(L10n.text("Show in Right Deck"))) {
            withAnimation(relocationAnimation) {
                model.activateModule(definition.id, on: .right)
            }
        }
    }

    private var relocationAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.28)
    }
}

private struct DeckModuleCard: View {
    let definition: PanelModuleDefinition
    let side: PanelSide
    @ObservedObject var model: SettingsPanelModel
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDropTarget = false

    var body: some View {
        HStack(spacing: 8) {
            DeckModuleLabel(definition: definition, model: model)
            Toggle(
                String(format: L10n.text("Automatically slide %@"), definition.displayTitle),
                isOn: Binding(
                    get: { model.isAutoSliding(definition.id) },
                    set: { model.setAutoSlideEnabled($0, for: definition.id) }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .frame(width: 36)
                .disabled(!isEnabled)
                .help(autoSlideHelp)
            Toggle(
                String(format: L10n.text("Show %@"), definition.displayTitle),
                isOn: Binding(
                    get: { model.isEnabled(definition.id) },
                    set: { enabled in
                        withAnimation(relocationAnimation) {
                            model.setEnabled(enabled, for: definition.id)
                        }
                    }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .frame(width: 36)
                .disabled(!model.canDisable(definition.id))
                .help(
                    model.canDisable(definition.id)
                        ? String(format: L10n.text("Run and show %@"), definition.displayTitle)
                        : L10n.text("Keep at least one module enabled to access Settings."))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(
                    isDropTarget
                        ? Color.accentColor.opacity(0.12)
                        : isRecentlyActivated
                            ? Color.accentColor.opacity(0.16)
                            : Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    isDropTarget || isRecentlyActivated
                        ? Color.accentColor : Color.primary.opacity(0.08),
                    lineWidth: isDropTarget || isRecentlyActivated ? 1.5 : 1))
        .scaleEffect(isDropTarget ? 1.015 : 1)
        .shadow(
            color: isDropTarget || isRecentlyActivated
                ? Color.accentColor.opacity(0.18) : .clear,
            radius: 5,
            y: 2)
        .animation(targetAnimation, value: isDropTarget)
        .animation(highlightAnimation, value: isRecentlyActivated)
        .matchedGeometryEffect(id: definition.id, in: namespace)
        .transition(.scale(scale: 0.97).combined(with: .opacity))
        .contentShape(Rectangle())
        .onDrop(
            of: [DeckModuleDragPayload.contentType],
            delegate: DeckModuleDropDelegate(isTargeted: $isDropTarget, animation: relocationAnimation) {
                model.dropModule($0, on: side, onto: definition.id)
            })
        .contextMenu {
            if let pane = definition.settingsPane {
                Button(String(format: L10n.text("Configure %@…"), definition.displayTitle)) { model.selectPane(pane) }
                Divider()
            }
            let destination = side.opposite
            Button(moveTitle) {
                withAnimation(relocationAnimation) {
                    model.moveModule(definition.id, to: destination)
                }
            }
            Button(L10n.text("Move to Inactive Modules")) {
                withAnimation(relocationAnimation) {
                    model.setEnabled(false, for: definition.id)
                }
            }
            .disabled(!model.canDisable(definition.id))
            Divider()
            Button(L10n.text("Move Up")) { model.moveModuleUp(definition.id) }
                .disabled(!model.canMoveModuleUp(definition.id))
            Button(L10n.text("Move Down")) { model.moveModuleDown(definition.id) }
                .disabled(!model.canMoveModuleDown(definition.id))
        }
        .accessibilityAction(named: Text(moveTitle)) {
            withAnimation(relocationAnimation) {
                model.moveModule(definition.id, to: side.opposite)
            }
        }
        .accessibilityAction(named: Text(L10n.text("Move to Inactive Modules"))) {
            guard model.canDisable(definition.id) else { return }
            withAnimation(relocationAnimation) {
                model.setEnabled(false, for: definition.id)
            }
        }
    }

    private var moveTitle: String {
        L10n.text(side.opposite == .left ? "Move to Left Deck" : "Move to Right Deck")
    }

    private var isEnabled: Bool { model.isEnabled(definition.id) }
    private var autoSlideHelp: String {
        if definition.id == .terminal {
            return L10n.text("Terminal slides only while compact and idle.")
        }
        return String(format: L10n.text("Automatically slide %@"), definition.displayTitle)
    }
    private var isRecentlyActivated: Bool {
        !reduceMotion && model.recentlyActivatedModule == definition.id
    }

    private var relocationAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    private var targetAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.12)
    }

    private var highlightAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.12)
    }
}

private struct DeckModuleDragPreview: View {
    let definition: PanelModuleDefinition
    let isEnabled: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
            Image(systemName: definition.symbolName)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(definition.displayTitle)
                    .fontWeight(.semibold)
                Text(definition.displaySubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(Color.accentColor.opacity(0.45)))
        .opacity(isEnabled ? 1 : 0.7)
        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        .fixedSize()
    }
}

private struct DeckModuleDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let animation: Animation?
    let onDrop: (PanelModuleID) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [DeckModuleDragPayload.contentType])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard
            let provider = info.itemProviders(
                for: [DeckModuleDragPayload.contentType]
            ).first
        else { return false }

        DeckModuleDragPayload.load(from: provider) { module in
            withAnimation(animation) { onDrop(module) }
        }
        return true
    }
}
