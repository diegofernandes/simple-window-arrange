import AppKit
import ZoneKit

/// Ações de teclado sobre a janela em foco: encaixar na zona N, ir para a zona
/// seguinte/anterior e mandar a janela para outro monitor mantendo a zona.
/// Cada ação relata o resultado em `feedback` (o HUD dos atalhos, ou o som de alerta).
final class WindowSnapper {
    private let state: AppState
    var feedback: SnapFeedback = BeepFeedback()

    init(state: AppState) {
        self.state = state
    }

    /// Encaixa a janela em foco na zona `number` (1 = primeira em ordem de leitura) da tela onde ela está.
    func snapFocused(toZoneNumber number: Int) {
        guard case let (window, _, screen)? = focusedWindow(),
              let layout = state.layout(for: screen) else { return }
        guard !layout.zones.isEmpty else {
            feedback.report(.emptyLayout(layout: layout, screen: screen))
            return
        }
        guard layout.zones.indices.contains(number - 1) else {
            feedback.report(.noSuchZone(requested: number, layout: layout, screen: screen))
            return
        }
        snap(window, to: number - 1, of: layout, on: screen)
    }

    /// Avança (`step` = 1) ou recua (`step` = -1) a janela em foco pelas zonas da tela.
    /// Ao passar da última zona, continua na primeira zona da tela seguinte.
    func cycleFocused(step: Int) {
        guard case let (window, frame, screen)? = focusedWindow(),
              let layout = state.layout(for: screen) else { return }
        let zones = layout.orderedZones
        guard !zones.isEmpty else { feedback.report(.emptyLayout(layout: layout, screen: screen)); return }
        let current = Geometry.bestMatchingZoneIndex(for: normalizedRect(frame, on: screen), in: zones)

        let next: Int
        if let current {
            next = current + step
        } else {
            next = step > 0 ? 0 : zones.count - 1
        }

        if zones.indices.contains(next) {
            snap(window, to: next, of: layout, on: screen)
            return
        }

        // Saiu do intervalo: passa para a tela vizinha.
        let screens = Screens.orderedScreens
        guard screens.count > 1, let idx = screens.firstIndex(of: screen) else {
            // Uma só tela: dá a volta.
            snap(window, to: (next + zones.count) % zones.count, of: layout, on: screen)
            return
        }
        let target = screens[(idx + step + screens.count) % screens.count]
        guard let targetLayout = state.layout(for: target) else { return }
        guard !targetLayout.zones.isEmpty else {
            feedback.report(.emptyLayout(layout: targetLayout, screen: target))
            return
        }
        snap(window, to: step > 0 ? 0 : targetLayout.zones.count - 1, of: targetLayout, on: target)
    }

    /// Move a janela em foco para o monitor vizinho, na zona equivalente (mesma posição relativa).
    func moveFocusedToScreen(step: Int) {
        let screens = Screens.orderedScreens
        guard case let (window, frame, screen)? = focusedWindow() else { return }
        guard screens.count > 1, let idx = screens.firstIndex(of: screen) else {
            feedback.report(.noOtherScreen(screen: screen))
            return
        }
        let target = screens[(idx + step + screens.count) % screens.count]
        let normalized = normalizedRect(frame, on: screen)
        let layout = state.layout(for: target)

        if let layout, let match = Geometry.bestMatchingZoneIndex(for: normalized, in: layout.orderedZones) {
            snap(window, to: match, of: layout, on: target)
        } else {
            state.place(window, normalized: normalized, on: target)
            feedback.report(.moved(layout: layout, screen: target))
        }
    }

    /// Ocupa toda a área útil da tela (respeitando o espaçamento).
    func fillFocused() {
        guard case let (window, _, screen)? = focusedWindow() else { return }
        state.place(window, normalized: CGRect(x: 0, y: 0, width: 1, height: 1), on: screen)
        feedback.report(.filled(layout: state.layout(for: screen), screen: screen))
    }

    // MARK: - Auxiliares

    /// Janela em foco, seu quadro e a tela onde está. Relata a falta de permissão ou de janela.
    private func focusedWindow() -> (AXWindow, CGRect, NSScreen)? {
        guard AXWindow.isTrusted else {
            feedback.report(.noPermission(screen: Screens.screenUnderMouse))
            return nil
        }
        guard let window = AXWindow.focused(), let frame = window.frame,
              let screen = Screens.screen(forAXRect: frame) else {
            feedback.report(.noFocusedWindow(screen: Screens.screenUnderMouse))
            return nil
        }
        return (window, frame, screen)
    }

    /// Encaixa na zona de índice `index` (ordem de leitura) e relata o resultado. Se, depois de
    /// conferido, a janela passar da zona (tamanho mínimo do app), relata também o aviso.
    private func snap(_ window: AXWindow, to index: Int, of layout: Layout, on screen: NSScreen) {
        let zones = layout.orderedZones
        feedback.report(.snapped(zoneIndex: index, layout: layout, screen: screen))
        state.place(window, normalized: zones[index].rect, on: screen) { [weak self] placed, target in
            guard let self, Geometry.overflows(placed, target: target) else { return }
            let windowRect = self.normalizedRect(placed, on: screen)
            guard let neighbor = Geometry.mostCoveredZoneIndex(by: windowRect, in: zones, excluding: index) else { return }
            let needed = placed.width > target.width + 2 ? placed.width : placed.height
            self.feedback.report(.tooLarge(zoneIndex: index, layout: layout, screen: screen,
                                           appName: window.appName ?? "A janela",
                                           neededPoints: Int(needed.rounded()),
                                           neighborIndex: neighbor, windowRect: windowRect))
        }
    }

    private func normalizedRect(_ frame: CGRect, on screen: NSScreen) -> CGRect {
        let area = Screens.axVisibleFrame(of: screen)
        return CGRect(x: (frame.minX - area.minX) / area.width,
                      y: (frame.minY - area.minY) / area.height,
                      width: frame.width / area.width,
                      height: frame.height / area.height)
    }
}
