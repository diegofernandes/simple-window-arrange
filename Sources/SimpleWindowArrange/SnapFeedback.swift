import AppKit
import ZoneKit

/// O que aconteceu depois de um atalho de teclado. `ShortcutHUD` mostra cada evento na tela;
/// com o HUD desligado, `BeepFeedback` toca o som de alerta nos erros.
enum SnapEvent {
    /// A janela foi para a zona `zoneIndex` (ordem de leitura) do layout.
    case snapped(zoneIndex: Int, layout: Layout, screen: NSScreen)
    /// A janela ficou maior que a zona (tamanho mínimo do app) e cobre parte da zona vizinha.
    /// `windowRect` é o quadro real da janela, normalizado na área útil do monitor.
    case tooLarge(zoneIndex: Int, layout: Layout, screen: NSScreen,
                  appName: String, neededPoints: Int, neighborIndex: Int, windowRect: CGRect)
    /// A janela ocupou a tela inteira (⌃⌥↩).
    case filled(layout: Layout?, screen: NSScreen)
    /// A janela foi para outro monitor sem zona equivalente e manteve a posição relativa.
    case moved(layout: Layout?, screen: NSScreen)
    /// ⌃⌥N com N maior que o número de zonas do layout.
    case noSuchZone(requested: Int, layout: Layout, screen: NSScreen)
    /// Nenhuma janela em foco (ou a Accessibility API não respondeu).
    case noFocusedWindow(screen: NSScreen?)
    /// O app ainda não tem a permissão de Acessibilidade.
    case noPermission(screen: NSScreen?)
    /// Atalho de monitor com um só monitor conectado.
    case noOtherScreen(screen: NSScreen)
    /// O layout do monitor não tem zonas.
    case emptyLayout(layout: Layout, screen: NSScreen)

    var isError: Bool {
        switch self {
        case .snapped, .tooLarge, .filled, .moved: return false
        case .noSuchZone, .noFocusedWindow, .noPermission, .noOtherScreen, .emptyLayout: return true
        }
    }
}

protocol SnapFeedback: AnyObject {
    func report(_ event: SnapEvent)
}

/// Sem HUD: erro toca o som de alerta, sucesso é silencioso.
final class BeepFeedback: SnapFeedback {
    func report(_ event: SnapEvent) {
        if event.isError { NSSound.beep() }
    }
}
