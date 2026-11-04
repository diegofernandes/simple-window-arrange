import AppKit
import ZoneKit

/// Ações de teclado sobre a janela em foco: encaixar na zona N, ir para a zona
/// seguinte/anterior e mandar a janela para outro monitor mantendo a zona.
final class WindowSnapper {
    private let state: AppState

    init(state: AppState) {
        self.state = state
    }

    /// Encaixa a janela em foco na zona `number` (1 = primeira em ordem de leitura) da tela onde ela está.
    func snapFocused(toZoneNumber number: Int) {
        guard let window = AXWindow.focused(), let frame = window.frame,
              let screen = Screens.screen(forAXRect: frame),
              let layout = state.layout(for: screen) else { NSSound.beep(); return }
        let zones = layout.orderedZones
        guard zones.indices.contains(number - 1) else { NSSound.beep(); return }
        window.setFrame(state.targetFrame(forNormalized: zones[number - 1].rect, on: screen))
    }

    /// Avança (`step` = 1) ou recua (`step` = -1) a janela em foco pelas zonas da tela.
    /// Ao passar da última zona, continua na primeira zona da tela seguinte.
    func cycleFocused(step: Int) {
        guard let window = AXWindow.focused(), let frame = window.frame,
              let screen = Screens.screen(forAXRect: frame),
              let layout = state.layout(for: screen), !layout.zones.isEmpty else { NSSound.beep(); return }
        let zones = layout.orderedZones
        let normalized = normalizedRect(frame, on: screen)
        let current = Geometry.bestMatchingZoneIndex(for: normalized, in: zones)

        let next: Int
        if let current {
            next = current + step
        } else {
            next = step > 0 ? 0 : zones.count - 1
        }

        if zones.indices.contains(next) {
            window.setFrame(state.targetFrame(forNormalized: zones[next].rect, on: screen))
            return
        }

        // Saiu do intervalo: passa para a tela vizinha.
        let screens = Screens.orderedScreens
        guard screens.count > 1, let idx = screens.firstIndex(of: screen) else {
            // Uma só tela: dá a volta.
            let wrapped = (next + zones.count) % zones.count
            window.setFrame(state.targetFrame(forNormalized: zones[wrapped].rect, on: screen))
            return
        }
        let target = screens[(idx + step + screens.count) % screens.count]
        guard let targetZones = state.layout(for: target)?.orderedZones, !targetZones.isEmpty else { return }
        let zone = step > 0 ? targetZones.first! : targetZones.last!
        window.setFrame(state.targetFrame(forNormalized: zone.rect, on: target))
    }

    /// Move a janela em foco para o monitor vizinho, na zona equivalente (mesma posição relativa).
    func moveFocusedToScreen(step: Int) {
        let screens = Screens.orderedScreens
        guard screens.count > 1, let window = AXWindow.focused(), let frame = window.frame,
              let screen = Screens.screen(forAXRect: frame),
              let idx = screens.firstIndex(of: screen) else { NSSound.beep(); return }
        let target = screens[(idx + step + screens.count) % screens.count]
        let normalized = normalizedRect(frame, on: screen)

        if let zones = state.layout(for: target)?.orderedZones,
           let match = Geometry.bestMatchingZoneIndex(for: normalized, in: zones) {
            window.setFrame(state.targetFrame(forNormalized: zones[match].rect, on: target))
        } else {
            window.setFrame(state.targetFrame(forNormalized: normalized, on: target))
        }
    }

    /// Ocupa toda a área útil da tela (respeitando o espaçamento).
    func fillFocused() {
        guard let window = AXWindow.focused(), let frame = window.frame,
              let screen = Screens.screen(forAXRect: frame) else { NSSound.beep(); return }
        window.setFrame(state.targetFrame(forNormalized: CGRect(x: 0, y: 0, width: 1, height: 1), on: screen))
    }

    private func normalizedRect(_ frame: CGRect, on screen: NSScreen) -> CGRect {
        let area = Screens.axVisibleFrame(of: screen)
        return CGRect(x: (frame.minX - area.minX) / area.width,
                      y: (frame.minY - area.minY) / area.height,
                      width: frame.width / area.width,
                      height: frame.height / area.height)
    }
}
