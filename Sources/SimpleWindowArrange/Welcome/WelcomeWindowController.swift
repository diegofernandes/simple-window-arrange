import AppKit
import Combine
import SwiftUI
import ZoneKit

/// Estado da tela de boas-vindas: passo atual, permissão (conferida a cada segundo) e monitor
/// selecionado no passo 2.
final class WelcomeModel: ObservableObject {
    enum Step: Int, CaseIterable {
        case permission, monitors, tryIt

        var title: String {
            switch self {
            case .permission: return "Permissão"
            case .monitors: return "Seus monitores"
            case .tryIt: return "Experimente"
            }
        }
    }

    let state: AppState
    /// Só o passo 1 (permissão), quando as boas-vindas já foram concluídas mas a permissão falta.
    let permissionOnly: Bool

    @Published var step: Step = .permission
    @Published var trusted = AXWindow.isTrusted
    @Published var selectedScreenKey: String?
    /// Caixa "Abrir ao iniciar sessão" do passo 3. Marcada por padrão na primeira vez; ao rever as
    /// boas-vindas, mostra o estado real. Só é aplicada ao clicar em "Começar".
    @Published var openAtLogin: Bool

    var onClose: (() -> Void)?
    var onFinish: (() -> Void)?

    private var timer: Timer?
    private var suggested = false
    private var stateChanges: AnyCancellable?

    init(state: AppState, permissionOnly: Bool) {
        self.state = state
        self.permissionOnly = permissionOnly
        openAtLogin = !state.config.hasCompletedOnboarding || LoginItem.isEnabled
        // As telas leem a configuração através deste modelo; repassa as mudanças dela para que
        // rótulos e miniaturas atualizem ao escolher um layout.
        stateChanges = state.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    func startPolling() {
        trusted = AXWindow.isTrusted
        state.refreshNativeTilingConflict()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            let now = AXWindow.isTrusted
            if self?.trusted != now { self?.trusted = now }
            // O aviso do passo 3 some sozinho quando a pessoa desliga a opção nos Ajustes.
            self?.state.refreshNativeTilingConflict()
        }
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    func openSystemSettings() {
        AXWindow.requestTrust()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func go(to step: Step) {
        if step == .monitors { suggestLayoutsIfNeeded() }
        self.step = step
    }

    /// Na primeira visita ao passo 2, cada monitor sem layout escolhido recebe o sugerido pelo
    /// formato da tela.
    private func suggestLayoutsIfNeeded() {
        guard !suggested else { return }
        suggested = true
        for screen in Screens.orderedScreens {
            let key = Screens.key(for: screen)
            if selectedScreenKey == nil { selectedScreenKey = key }
            guard state.config.screenAssignments[key] == nil else { continue }
            let size = screen.visibleFrame.size
            let id = Presets.suggestedPresetID(width: Double(size.width), height: Double(size.height))
            if let preset = Presets.preset(id: id) { assign(preset, toScreen: key) }
        }
    }

    /// Usa o layout do preset (pelo nome) se já existir; senão, cria um a partir dele.
    func assign(_ preset: Preset, toScreen key: String) {
        var config = state.config
        let layoutID: UUID
        if let existing = config.layouts.first(where: { $0.name == preset.name }) {
            layoutID = existing.id
        } else {
            let layout = preset.makeLayout()
            config.layouts.append(layout)
            layoutID = layout.id
        }
        config.screenAssignments[key] = layoutID
        state.config = config
    }

    func presetID(forScreen key: String) -> String? {
        guard let layout = state.config.layout(forScreen: key) else { return nil }
        return Presets.all.first { $0.name == layout.name }?.id
    }
}

/// Janela de boas-vindas: 720 × 540, sem redimensionar, só com o botão de fechar.
/// Fechar conta como concluído, a não ser que a permissão ainda falte.
final class WelcomeWindowController: NSWindowController, NSWindowDelegate {
    let model: WelcomeModel
    private var finished = false

    init(state: AppState, permissionOnly: Bool, onFinish: @escaping () -> Void) {
        model = WelcomeModel(state: state, permissionOnly: permissionOnly)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
                              styleMask: [.titled, .closable],
                              backing: .buffered,
                              defer: false)
        window.title = permissionOnly ? "Permissão de Acessibilidade" : "Bem-vindo ao Simple Window Arrange"
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: WelcomeView(model: model))
        window.setContentSize(NSSize(width: 720, height: 540))
        window.center()
        super.init(window: window)
        window.delegate = self

        model.onClose = { [weak self] in self?.close() }
        model.onFinish = { [weak self] in
            guard let self else { return }
            self.finished = true
            self.applyLoginItemChoice()
            self.model.state.config.hasCompletedOnboarding = true
            self.close()
            onFinish()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

    func present() {
        model.startPolling()
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Fechar a janela antes de "Começar" não liga nada.
    private func applyLoginItemChoice() {
        if model.openAtLogin != LoginItem.isEnabled {
            LoginItem.setEnabled(model.openAtLogin)
        }
    }

    func windowWillClose(_ notification: Notification) {
        model.stopPolling()
        EditorWindowController.updateActivationPolicy()
        if !finished && AXWindow.isTrusted {
            model.state.config.hasCompletedOnboarding = true
        }
    }
}
