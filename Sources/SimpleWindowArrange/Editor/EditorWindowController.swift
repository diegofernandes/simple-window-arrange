import AppKit
import SwiftUI

/// Janela do editor de layouts. Como o app vive na barra de menus (sem ícone no Dock),
/// a janela é ativada explicitamente ao abrir.
final class EditorWindowController: NSWindowController {
    convenience init(state: AppState) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Simple Window Arrange — Layouts"
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: LayoutEditorView(state: state))
        window.center()
        self.init(window: window)
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}
