import AppKit

/// O que aconteceu depois de um atalho de teclado. Hoje só os erros viram um som de alerta;
/// na Fase 1 o HUD dos atalhos vai implementar `SnapFeedback` e mostrar cada evento na tela.
enum SnapEvent {
    /// A janela foi para a zona `zoneNumber` (de `zoneCount`) do layout `layoutName` na tela `screenName`.
    case snapped(zoneNumber: Int, zoneCount: Int, layoutName: String, screenName: String)
    /// A janela foi para outro monitor sem zona equivalente e manteve a posição relativa.
    case movedToScreen(screenName: String)
    /// A janela ocupou a tela inteira.
    case filled(screenName: String)
    /// Nenhuma janela em foco (ou a Accessibility API não respondeu).
    case noFocusedWindow
    /// ⌃⌥N com N maior que o número de zonas do layout.
    case noSuchZone(requested: Int, available: Int, layoutName: String)
    /// Atalho de monitor com um só monitor conectado.
    case noOtherScreen
    /// O layout da tela não tem zonas.
    case emptyLayout(layoutName: String)
}

protocol SnapFeedback: AnyObject {
    func report(_ event: SnapEvent)
}

/// Comportamento atual (decisão de design): erro toca o som de alerta, sucesso é silencioso.
final class BeepFeedback: SnapFeedback {
    func report(_ event: SnapEvent) {
        switch event {
        case .noFocusedWindow, .noSuchZone, .noOtherScreen, .emptyLayout:
            NSSound.beep()
        case .snapped, .movedToScreen, .filled:
            break
        }
    }
}
