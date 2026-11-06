import AppKit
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

    /// Estado do app, usado por quem não recebe o estado diretamente (ex.: o HUD).
    var appState: AppState { state }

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
            }
        }

        if !state.config.hasCompletedOnboarding {
            showWelcome(permissionOnly: false)
        } else if !AXWindow.isTrusted {
            showWelcome(permissionOnly: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        dragSnap.stop()
        hotKeys.unregisterAll()
    }

    // MARK: - Menu da barra

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !AXWindow.isTrusted {
            menu.addItem(item("⚠️ Conceder permissão de Acessibilidade…", #selector(openAccessibilitySettings)))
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
        menu.addItem(item("Sair do Simple Window Arrange", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    @objc private func selectLayout(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? LayoutChoice else { return }
        state.config.screenAssignments[choice.screenKey] = choice.layoutID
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
