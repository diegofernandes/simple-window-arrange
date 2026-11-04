import AppKit

@main
enum SimpleWindowArrangeApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // App de barra de menus: sem ícone no Dock (também definido via LSUIElement no Info.plist).
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
