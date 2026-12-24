import AppKit
import Combine
import ZoneKit

/// `UndoManager` com os títulos do menu em português ("Desfazer Remover zona").
final class EditorUndoManager: UndoManager {
    override func undoMenuTitle(forUndoActionName actionName: String) -> String {
        actionName.isEmpty ? "Desfazer" : "Desfazer \(actionName)"
    }

    override func redoMenuTitle(forUndoActionName actionName: String) -> String {
        actionName.isEmpty ? "Refazer" : "Refazer \(actionName)"
    }
}

/// Estado do editor de layouts: seleção e histórico de desfazer.
/// Cada passo guarda a configuração (layouts, monitores, espaçamento, tecla) e a seleção de antes
/// e de depois. Desfazer restaura a seleção e só os valores que o passo mudou: o que foi alterado
/// fora do editor (barra de menus, boas-vindas) fica como está. Toda mudança na configuração feita no editor é um passo. Grade, seleção e monitor de pré-visualização não entram
/// no histórico. O histórico é da janela e é apagado quando ela fecha.
final class EditorModel: ObservableObject {
    let state: AppState
    let undoManager = EditorUndoManager()

    @Published var selectedLayoutID: UUID?
    @Published var selectedZoneID: UUID?

    struct Snapshot {
        var config: AppConfig
        var layoutID: UUID?
        var zoneID: UUID?
    }

    /// Um passo do histórico: como estava antes e como ficou depois.
    private struct Step {
        var before: Snapshot
        var after: Snapshot
    }

    /// Nome em edição: o layout, o nome original e a seleção de quando a digitação começou.
    private struct PendingRename {
        var layoutID: UUID
        var name: String
        var selectedLayoutID: UUID?
        var selectedZoneID: UUID?
    }

    /// Mudanças em andamento que viram um passo só no fim (nome do layout, arraste do espaçamento).
    private var pendingRename: PendingRename?
    private var pendingContinuous: Snapshot?
    private var observers: [NSObjectProtocol] = []

    static let maxSteps = 50

    init(state: AppState) {
        self.state = state
        undoManager.levelsOfUndo = Self.maxSteps
        // Os botões de desfazer/refazer acompanham o histórico.
        let names: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange,
                                          .NSUndoManagerDidRedoChange, .NSUndoManagerWillCloseUndoGroup]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: undoManager,
                                                                    queue: .main) { [weak self] _ in
                self?.objectWillChange.send()
            })
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Histórico

    var canUndo: Bool { undoManager.canUndo }
    var canRedo: Bool { undoManager.canRedo }
    var undoHelp: String {
        canUndo ? "\(undoManager.undoMenuItemTitle) (⌘Z)" : "Desfazer (⌘Z)"
    }
    var redoHelp: String {
        canRedo ? "\(undoManager.redoMenuItemTitle) (⇧⌘Z)" : "Refazer (⇧⌘Z)"
    }

    func undo() {
        finishRename()
        if undoManager.canUndo { undoManager.undo() }
    }

    func redo() {
        finishRename()
        if undoManager.canRedo { undoManager.redo() }
    }

    func clearHistory() {
        pendingRename = nil
        pendingContinuous = nil
        undoManager.removeAllActions()
        objectWillChange.send()
    }

    private func snapshot() -> Snapshot {
        Snapshot(config: state.config, layoutID: selectedLayoutID, zoneID: selectedZoneID)
    }

    /// Executa uma mudança como um passo do histórico, com o nome que aparece no menu.
    /// Se o nome estava em edição, o que já foi digitado vira um passo próprio antes desta
    /// ação; o que for digitado depois começa outro passo.
    func perform(_ name: String, _ change: () -> Void) {
        if finishRename() { startNewUndoGroup() }
        let before = snapshot()
        change()
        commit(name, before: before)
    }

    /// O UndoManager junta tudo o que é registrado num mesmo evento num passo só. Quando um
    /// clique fecha o nome em edição e faz outra ação, fecha o grupo do evento e abre outro,
    /// para os dois virarem passos separados no ⌘Z.
    private func startNewUndoGroup() {
        guard undoManager.groupingLevel > 0 else { return }
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
    }

    @discardableResult
    private func commit(_ name: String, before: Snapshot) -> Bool {
        guard state.config != before.config else { return false }
        register(Step(before: before, after: snapshot()), name: name)
        return true
    }

    private func register(_ step: Step, name: String) {
        undoManager.registerUndo(withTarget: self) { model in
            model.revert(step, name: name)
        }
        undoManager.setActionName(name)
        objectWillChange.send()
    }

    private func revert(_ step: Step, name: String) {
        state.config = state.config.reverting(from: step.after.config, to: step.before.config)
        selectedLayoutID = step.before.layoutID
        selectedZoneID = step.before.zoneID
        // Registrar durante o desfazer cria o passo de refazer (e vice-versa).
        register(Step(before: step.after, after: step.before), name: name)
    }

    /// Nome do layout: o passo começa na primeira letra digitada e termina ao sair do campo,
    /// ao apertar Return, antes de qualquer outra ação, ou quando o campo deixa de estar em
    /// edição (conferido ao consultar o histórico, ex.: ao abrir o menu Editar ou usar ⌘Z).
    func rename(layoutAt index: Int, to name: String) {
        guard state.config.layouts.indices.contains(index),
              state.config.layouts[index].name != name else { return }
        if pendingRename == nil {
            let layout = state.config.layouts[index]
            pendingRename = PendingRename(layoutID: layout.id, name: layout.name,
                                          selectedLayoutID: selectedLayoutID, selectedZoneID: selectedZoneID)
        }
        state.config.layouts[index].name = name
    }

    /// Fecha o nome em edição como um passo. Devolve se registrou algum passo.
    @discardableResult
    func finishRename() -> Bool {
        guard let pending = pendingRename else { return false }
        pendingRename = nil
        // O "antes" é a configuração atual só com o nome antigo: o que mudou fora do editor
        // durante a digitação não entra no passo.
        var before = Snapshot(config: state.config, layoutID: pending.selectedLayoutID, zoneID: pending.selectedZoneID)
        guard let index = before.config.layouts.firstIndex(where: { $0.id == pending.layoutID }) else { return false }
        before.config.layouts[index].name = pending.name
        guard state.config != before.config else { return false }
        // Refazer também seleciona o layout renomeado, mesmo que a seleção já tenha mudado.
        let after = Snapshot(config: state.config, layoutID: pending.selectedLayoutID, zoneID: pending.selectedZoneID)
        register(Step(before: before, after: after), name: "Renomear")
        return true
    }

    /// Controles contínuos (o espaçamento): um passo por arraste.
    func continuousEditing(_ name: String, began: Bool) {
        if began {
            finishRename()
            pendingContinuous = snapshot()
        } else if let before = pendingContinuous {
            pendingContinuous = nil
            commit(name, before: before)
        }
    }

    // MARK: - Ações do editor

    var layoutIndex: Int? {
        guard let id = selectedLayoutID else { return nil }
        return state.config.layouts.firstIndex { $0.id == id }
    }

    func addLayout(_ layout: ZoneKit.Layout, actionName: String = "Novo layout") {
        perform(actionName) {
            state.config.layouts.append(layout)
            selectedLayoutID = layout.id
            selectedZoneID = nil
        }
    }

    func duplicateSelected() {
        guard let index = layoutIndex else { return }
        let original = state.config.layouts[index]
        let copy = ZoneKit.Layout(name: original.name + " (cópia)",
                                  zones: original.zones.map { Zone(x: $0.x, y: $0.y, width: $0.width, height: $0.height) })
        addLayout(copy, actionName: "Duplicar layout")
    }

    func deleteSelected() {
        guard let index = layoutIndex, state.config.layouts.count > 1 else { return }
        perform("Excluir layout") {
            // Troca a seleção antes de remover, para a tela não ler um índice que deixou de existir.
            var config = state.config
            let removed = config.layouts.remove(at: index)
            selectedLayoutID = config.layouts.first?.id
            selectedZoneID = nil
            config.screenAssignments = config.screenAssignments.filter { $0.value != removed.id }
            if config.defaultLayoutID == removed.id { config.defaultLayoutID = config.layouts.first?.id }
            state.config = config
        }
    }

    func createZone(_ zone: Zone) {
        guard let index = layoutIndex else { return }
        perform("Criar zona") {
            state.config.layouts[index].zones.append(zone)
            selectedZoneID = zone.id
        }
    }

    func splitSelected(_ axis: SplitAxis) {
        guard let index = layoutIndex, let id = selectedZoneID,
              let zi = state.config.layouts[index].zones.firstIndex(where: { $0.id == id }) else { return }
        perform("Dividir zona") {
            let parts = Geometry.split(state.config.layouts[index].zones[zi], axis: axis, parts: 2)
            state.config.layouts[index].zones.replaceSubrange(zi...zi, with: parts)
            selectedZoneID = parts.first?.id
        }
    }

    var canRemoveZone: Bool {
        guard let index = layoutIndex, let id = selectedZoneID else { return false }
        return state.config.layouts[index].zones.contains { $0.id == id }
    }

    func removeSelectedZone() {
        guard canRemoveZone, let index = layoutIndex, let id = selectedZoneID else { return }
        perform("Remover zona") {
            state.config.layouts[index].zones.removeAll { $0.id == id }
            selectedZoneID = nil
        }
    }

    func clearZones() {
        guard let index = layoutIndex else { return }
        perform("Limpar zonas") {
            state.config.layouts[index].zones.removeAll()
            selectedZoneID = nil
        }
    }

    func assign(layoutID: UUID, toScreen key: String) {
        perform("Trocar layout do monitor") {
            state.assign(layoutID: layoutID, toScreenKey: key)
        }
    }

    func setShowShortcutHUD(_ show: Bool) {
        perform("Mostrar HUD") {
            state.config.showShortcutHUD = show
        }
    }

    func setDragModifier(_ modifier: DragModifier) {
        perform("Tecla de arraste") {
            state.config.dragModifier = modifier
        }
    }
}
