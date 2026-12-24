import AppKit
import Combine
import ZoneKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let state = AppState()
    private lazy var snapper = WindowSnapper(state: state)
    private lazy var dragSnap = DragSnapController(state: state)
    private let hotKeys = HotKeyManager()
    private var statusItem: NSStatusItem!
    private var editor: EditorWindowController?
    private var welcome: WelcomeWindowController?
    private var trustTimer: Timer?
    /// Ponto laranja no ícone da barra de menus: falta a permissão ou há conflito com o ⌥ do macOS.
    private let attentionDot = NSView()
    private var observers: [AnyCancellable] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Simple Window Arrange")
            button.image?.isTemplate = true
        }
        NSApp.mainMenu = MainMenu.make()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        installAttentionDot()

        AXWindow.configureMessagingTimeout()
        snapper.feedback = ShortcutHUD(state: state)
        DefaultHotKeys.install(on: hotKeys, snapper: snapper)
        dragSnap.start()

        // A permissão de Acessibilidade só é pedida pelo botão da tela de boas-vindas.
        if !AXWindow.isTrusted {
            // Quando a permissão for concedida, reinicia o monitor de arraste.
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard AXWindow.isTrusted else { return }
                timer.invalidate()
                self?.dragSnap.start()
                self?.updateAttentionDot()
            }
        }

        // O conflito com o ⌥ do macOS é reconsultado ao trocar de app (ex.: ao voltar dos Ajustes
        // do Sistema) e o ponto acompanha o resultado.
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] _ in
                self?.state.refreshNativeTilingConflict()
                self?.updateAttentionDot()
            }
            .store(in: &observers)
        state.$nativeTilingConflict
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateAttentionDot() }
            .store(in: &observers)

        if !state.config.hasCompletedOnboarding {
            showWelcome(permissionOnly: false)
        } else if !AXWindow.isTrusted {
            showWelcome(permissionOnly: true)
        }
    }

    /// Abrir o app de novo (Finder, Spotlight, Dock) com ele já rodando mostra uma janela. É o
    /// caminho de quem não vê o ícone na barra de menus, por exemplo atrás do notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let welcome, welcome.window?.isVisible == true {
            welcome.present()
        } else if !state.config.hasCompletedOnboarding {
            showWelcome(permissionOnly: false)
        } else {
            openEditor()
        }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        dragSnap.stop()
        hotKeys.unregisterAll()
        state.flush()
    }

    // MARK: - Menu da barra

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        state.refreshNativeTilingConflict()
        updateAttentionDot()

        if !AXWindow.isTrusted {
            menu.addItem(item("⚠️ Conceder permissão de Acessibilidade…", #selector(openAccessibilitySettings)))
            menu.addItem(.separator())
        }

        // Depois do aviso de permissão, quando os dois faltam.
        if state.nativeTilingConflict {
            addNativeTilingWarning(to: menu)
            menu.addItem(.separator())
        }

        let screens = Screens.orderedScreens
        for screen in screens {
            let title = screens.count > 1 ? "Layout em \(screen.localizedName)" : "Layout"
            let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            let current = state.layout(for: screen)?.id
            for layout in state.config.layouts {
                let entry = item(layout.name, #selector(selectLayout(_:)))
                entry.state = layout.id == current ? .on : .off
                entry.representedObject = LayoutChoice(screenKey: Screens.key(for: screen), layoutID: layout.id)
                submenu.addItem(entry)
            }
            parent.submenu = submenu
            menu.addItem(parent)
        }

        menu.addItem(item("Editar layouts…", #selector(openEditor), key: ","))
        menu.addItem(item("Boas-vindas…", #selector(openWelcome)))
        menu.addItem(.separator())

        let help = NSMenuItem(title: "Atalhos", action: nil, keyEquivalent: "")
        let helpMenu = NSMenu()
        for line in [
            "Arrastar janela + \(state.config.dragModifier.displayName): encaixar na zona",
            "… + ⇧ Shift: ocupar várias zonas",
            "⌃⌥1 … ⌃⌥9: ir para a zona N",
            "⌃⌥← / ⌃⌥→: zona anterior / seguinte",
            "⌃⌥⇧← / ⌃⌥⇧→: mover para outro monitor",
            "⌃⌥↩: ocupar a tela inteira",
        ] {
            let entry = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            entry.isEnabled = false
            helpMenu.addItem(entry)
        }
        help.submenu = helpMenu
        menu.addItem(help)

        menu.addItem(.separator())
        let loginItem = item("Abrir ao iniciar sessão", #selector(toggleLoginItem))
        loginItem.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        menu.addItem(item("Sair do Simple Window Arrange", #selector(quit), key: "q"))
    }

    /// Cabeçalho não clicável com triângulo laranja, uma linha de explicação e as duas ações.
    private func addNativeTilingWarning(to menu: NSMenu) {
        let header = NSMenuItem(title: "O macOS também usa ⌥ ao arrastar", action: nil, keyEquivalent: "")
        let triangle = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Aviso")
        header.image = triangle?.withSymbolConfiguration(.init(paletteColors: [.systemOrange]))
        header.attributedTitle = NSAttributedString(string: header.title, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ])
        header.isEnabled = false
        menu.addItem(header)

        let detail = NSMenuItem(title: "O encaixe do sistema passa na frente das suas zonas.", action: nil, keyEquivalent: "")
        detail.attributedTitle = NSAttributedString(string: detail.title, attributes: [
            .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
        detail.isEnabled = false
        menu.addItem(detail)

        menu.addItem(item("Abrir Ajustes de Janelas…", #selector(openWindowSettings)))
        menu.addItem(item("Usar ⌃ Control para encaixar", #selector(useControlForDrag)))
    }

    /// Liga ou desliga o item de início. Se a pessoa o desligou em Itens de Início, o macOS não
    /// deixa o app religar sozinho: marcar abre esses Ajustes. Numa falha, o menu só volta ao
    /// estado real na próxima vez que abrir.
    @objc private func toggleLoginItem() {
        switch LoginItem.status {
        case .enabled: LoginItem.setEnabled(false)
        case .disabled: LoginItem.setEnabled(true)
        case .blockedInSettings: LoginItem.openSettings()
        }
    }

    @objc private func openWindowSettings() {
        NativeTilingCheck.openSettings()
    }

    /// Pelo editor quando ele existe, para a troca entrar no ⌘Z como "Tecla de arraste".
    @objc private func useControlForDrag() {
        if let editor {
            editor.model.setDragModifier(.control)
        } else {
            state.config.dragModifier = .control
        }
    }

    private func installAttentionDot() {
        guard let button = statusItem.button else { return }
        let size: CGFloat = 7
        attentionDot.wantsLayer = true
        attentionDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        attentionDot.layer?.cornerRadius = size / 2
        attentionDot.translatesAutoresizingMaskIntoConstraints = false
        attentionDot.isHidden = true
        button.addSubview(attentionDot)
        NSLayoutConstraint.activate([
            attentionDot.widthAnchor.constraint(equalToConstant: size),
            attentionDot.heightAnchor.constraint(equalToConstant: size),
            attentionDot.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
            attentionDot.topAnchor.constraint(equalTo: button.topAnchor, constant: 3),
        ])
        updateAttentionDot()
    }

    private func updateAttentionDot() {
        let needsAttention = !AXWindow.isTrusted || state.nativeTilingConflict
        attentionDot.isHidden = !needsAttention
        statusItem?.button?.setAccessibilityValue(needsAttention ? "Requer atenção" : nil)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    @objc private func selectLayout(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? LayoutChoice else { return }
        state.assign(layoutID: choice.layoutID, toScreenKey: choice.screenKey)
    }

    @objc private func openEditor() {
        if editor == nil { editor = EditorWindowController(state: state) }
        editor?.present()
    }

    @objc private func openAccessibilitySettings() {
        showWelcome(permissionOnly: true)
    }

    @objc private func openWelcome() {
        showWelcome(permissionOnly: false)
    }

    private func showWelcome(permissionOnly: Bool) {
        if let welcome, welcome.window?.isVisible == true, welcome.model.permissionOnly == permissionOnly {
            welcome.present()
            return
        }
        welcome?.close()
        welcome = WelcomeWindowController(state: state, permissionOnly: permissionOnly) { [weak self] in
            self?.blinkStatusItem()
        }
        welcome?.present()
    }

    /// Ao terminar as boas-vindas, o ícone da barra de menus pisca para mostrar onde o app fica.
    private func blinkStatusItem() {
        guard let button = statusItem.button else { return }
        button.highlight(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            button.highlight(false)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

private final class LayoutChoice: NSObject {
    let screenKey: String
    let layoutID: UUID

    init(screenKey: String, layoutID: UUID) {
        self.screenKey = screenKey
        self.layoutID = layoutID
    }
}
