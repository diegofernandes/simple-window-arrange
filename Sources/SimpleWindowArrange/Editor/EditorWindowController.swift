import AppKit
import SwiftUI

/// Janela do editor de layouts. Como o app vive na barra de menus (sem ícone no Dock),
/// a janela é ativada explicitamente ao abrir. Enquanto ela está aberta, o app mostra a barra de
/// menus (com o menu Editar: ⌘Z, ⇧⌘Z, ⌫) e volta a ficar só na barra de menus ao fechar.
final class EditorWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let model: EditorModel
    /// Histórico próprio do campo de texto, para ⌘Z durante a digitação desfazer letras e não
    /// passos do editor. O nome inteiro vira um passo ("Renomear") ao sair do campo.
    private let textUndoManager = EditorUndoManager()
    private var keyMonitor: Any?

    init(state: AppState) {
        model = EditorModel(state: state)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Simple Window Arrange — Layouts"
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: LayoutEditorView(model: model))
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

    func present() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    // MARK: - NSWindowDelegate

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        if window.firstResponder is NSText { return textUndoManager }
        // Fora do campo de texto, um nome em edição já terminou: vira passo antes de o menu
        // Editar ou o ⌘Z consultarem o histórico.
        model.finishRename()
        return model.undoManager
    }

    func windowDidResignKey(_ notification: Notification) {
        model.finishRename()
    }

    func windowWillClose(_ notification: Notification) {
        model.finishRename()
        model.clearHistory()
        textUndoManager.removeAllActions()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        Self.updateActivationPolicy()
    }

    /// Ícone no Dock e barra de menus só enquanto houver um editor aberto. Chamado ao fechar o
    /// editor e também ao fechar outras janelas do app (ex.: boas-vindas).
    static func updateActivationPolicy() {
        DispatchQueue.main.async {
            let editorOpen = NSApp.windows.contains { $0.isVisible && $0.windowController is EditorWindowController }
            let policy: NSApplication.ActivationPolicy = editorOpen ? .regular : .accessory
            if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        }
    }

    // MARK: - ⌫ remove a zona selecionada

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window,
                  Self.isDeleteKey(event),
                  !(window.firstResponder is NSText),
                  window.attachedSheet == nil,
                  self.model.canRemoveZone else { return event }
            self.model.removeSelectedZone()
            return nil
        }
    }

    private static func isDeleteKey(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        // 51 = Delete (⌫), 117 = Forward Delete (⌦).
        return mods.isEmpty && (event.keyCode == 51 || event.keyCode == 117)
    }

    /// Item "Apagar zona" do menu Editar. Desabilitado durante a digitação, para o ⌫ chegar ao campo.
    @objc func deleteZone(_ sender: Any?) {
        model.removeSelectedZone()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(deleteZone(_:)) {
            return model.canRemoveZone && !(window?.firstResponder is NSText)
        }
        return true
    }
}
