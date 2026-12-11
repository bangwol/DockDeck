import AppKit
import SwiftUI

struct ModuleSearch {
    private let terms: [String]

    init(_ query: String) {
        terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    func matches(pane: SettingsPaneID?, module: PanelModuleDefinition?) -> Bool {
        guard !terms.isEmpty else { return true }
        var fields: [String] = []
        if let pane {
            fields += [pane.titleKey, pane.title, pane.subtitleKey, pane.subtitle, pane.rawValue]
        }
        if let module {
            fields += [module.title, module.displayTitle, module.subtitle, module.displaySubtitle, module.id.rawValue]
        }
        if pane == .systemStats {
            fields += SystemStatsMetric.allCases.flatMap { [$0.title, L10n.text($0.title)] }
        }
        if pane == .decks {
            fields += ["Automatic Slide", L10n.text("Automatic Slide"), "Deck Profiles", L10n.text("Deck Profiles")]
        }
        let text = fields.joined(separator: " ")
        return terms.allSatisfy { text.localizedCaseInsensitiveContains($0) }
    }
}

final class ModulePickerModel: ObservableObject {
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            modules = filteredModules()
            selection = modules.first?.id
        }
    }
    @Published var selection: PanelModuleID?
    @Published private(set) var modules: [PanelModuleDefinition] = []
    private(set) var configuration: PanelDeckConfiguration
    private(set) var active: Set<PanelModuleID>

    init(configuration: PanelDeckConfiguration, active: Set<PanelModuleID>) {
        self.configuration = configuration
        self.active = active
        modules = filteredModules()
        selection = modules.first?.id
    }

    func update(configuration: PanelDeckConfiguration, active: Set<PanelModuleID>) {
        guard self.configuration != configuration || self.active != active else { return }
        self.configuration = configuration
        self.active = active
        modules = filteredModules()
        if !modules.contains(where: { $0.id == selection }) { selection = modules.first?.id }
    }

    private func filteredModules() -> [PanelModuleDefinition] {
        let search = ModuleSearch(query)
        return (configuration.left + configuration.right).compactMap { id in
            guard configuration.contains(id), let module = PanelModuleRegistry.definition(for: id),
                search.matches(pane: module.settingsPane, module: module) else { return nil }
            return module
        }
    }

    func move(_ delta: Int) {
        guard !modules.isEmpty else { selection = nil; return }
        let current = modules.firstIndex(where: { $0.id == selection }) ?? 0
        selection = modules[min(max(current + min(max(delta, -1), 1), 0), modules.count - 1)].id
    }
}

final class ModulePickerController: NSObject, NSWindowDelegate {
    let window: NSPanel
    private let model: ModulePickerModel
    private var keyMonitor: Any?
    private let onSelect: (PanelModuleID, Bool) -> Void
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void = {}, onSelect: @escaping (PanelModuleID, Bool) -> Void) {
        model = ModulePickerModel(configuration: PanelSettings.deckConfiguration,
            active: Set(PanelSide.allCases.compactMap { PanelSettings.activeModule(on: $0) }))
        window = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 400),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        self.onSelect = onSelect
        self.onClose = onClose
        super.init()
        window.title = L10n.text("Find Module")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: ModulePickerView(model: model) { [weak self] detail in
            self?.submit(detail: detail)
        })
        window.center()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, self.window.isKeyWindow,
                (self.window.firstResponder as? NSTextInputClient)?.hasMarkedText() != true else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if modifiers == .command, event.keyCode == 36 || event.keyCode == 76 {
                self.submit(detail: true)
                return nil
            }
            guard modifiers.isEmpty else { return event }
            switch event.keyCode {
            case 125: self.model.move(1)
            case 126: self.model.move(-1)
            case 36, 76: self.submit(detail: false)
            case 53: self.window.close()
            default: return event
            }
            return nil
        }
    }

    deinit { if let keyMonitor { NSEvent.removeMonitor(keyMonitor) } }

    func windowDidBecomeKey(_ notification: Notification) {
        refreshIfVisible()
    }

    func refreshIfVisible() {
        guard window.isVisible else { return }
        model.update(configuration: PanelSettings.deckConfiguration,
            active: Set(PanelSide.allCases.compactMap { PanelSettings.activeModule(on: $0) }))
    }

    func windowWillClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        DispatchQueue.main.async(execute: onClose)
    }

    private func submit(detail: Bool) {
        guard let module = model.selection, !detail || module != .terminal,
            model.modules.contains(where: { $0.id == module }) else { return }
        window.close()
        onSelect(module, detail)
    }
}

private struct ModulePickerView: View {
    @ObservedObject var model: ModulePickerModel
    let onSelect: (Bool) -> Void

    var body: some View {
        VStack(spacing: 12) {
            SettingsSearchField(title: L10n.text("Search enabled modules"), text: $model.query, focusOnAppear: true)
            ScrollViewReader { proxy in
                List(selection: $model.selection) {
                    ForEach(model.modules) { module in
                        HStack(spacing: 10) {
                            Image(systemName: module.symbolName)
                                .frame(width: 22)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(module.displayTitle).fontWeight(.medium)
                                Text(module.displaySubtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text(L10n.text(model.configuration.side(containing: module.id) == .left ? "Left" : "Right"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Image(systemName: "checkmark.circle.fill")
                                .opacity(model.active.contains(module.id) ? 1 : 0)
                                .accessibilityLabel(L10n.text("Currently displayed"))
                                .accessibilityHidden(!model.active.contains(module.id))
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .tag(module.id)
                        .onTapGesture(count: 2) { model.selection = module.id; onSelect(false) }
                    }
                }
                .overlay {
                    if model.modules.isEmpty { Text(L10n.text("No matching modules")).foregroundStyle(.secondary) }
                }
                .onChange(of: model.selection) { id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            HStack {
                Text(L10n.text("↑ ↓ Select · ↩ Show · ⌘↩ Detail"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Open Detail")) { onSelect(true) }
                    .disabled(model.selection == nil || model.selection == .terminal)
                Button(L10n.text("Show Module")) { onSelect(false) }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.selection == nil)
            }
        }
        .padding(16)
    }
}
