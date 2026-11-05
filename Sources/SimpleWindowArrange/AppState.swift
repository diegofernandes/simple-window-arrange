import AppKit
import Combine
import ZoneKit

/// Estado central do app: configuração carregada do disco e persistida a cada mudança.
final class AppState: ObservableObject {
    @Published var config: AppConfig {
        didSet {
            guard config != oldValue else { return }
            do {
                try store.save(config)
            } catch {
                NSLog("SimpleWindowArrange: falha ao salvar configuração: \(error)")
            }
        }
    }

    let store: ConfigStore

    init(store: ConfigStore = ConfigStore(url: ConfigStore.defaultURL)) {
        self.store = store
        self.config = store.load()
    }

    func layout(for screen: NSScreen) -> Layout? {
        config.layout(forScreen: Screens.key(for: screen))
    }

    func assign(layoutID: UUID, to screen: NSScreen) {
        config.screenAssignments[Screens.key(for: screen)] = layoutID
    }

    /// Retângulo AX final de uma zona (ou união de zonas) numa tela, já com o espaçamento.
    func targetFrame(forNormalized rect: CGRect, on screen: NSScreen) -> CGRect {
        Geometry.frame(forNormalized: rect, in: Screens.axVisibleFrame(of: screen), gap: config.gap)
    }

    /// Encaixa a janela na zona. Se o app impõe um tamanho mínimo maior que a zona, a janela
    /// fica maior que ela, alinhada à borda externa da zona e sempre dentro do monitor.
    func place(_ window: AXWindow, normalized rect: CGRect, on screen: NSScreen) {
        let target = targetFrame(forNormalized: rect, on: screen)
        let bounds = Screens.axVisibleFrame(of: screen).insetBy(dx: config.gap, dy: config.gap)
        window.setFrame(target)

        // Alguns apps aplicam o novo quadro de forma assíncrona (ou o sistema o limita pela tela
        // antiga ao trocar de monitor). Confere logo depois, reaplica uma vez se não bateu e só
        // então ajusta a posição ao tamanho que o app de fato aceitou.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            if let current = window.frame, !Self.matches(current, target) {
                window.setFrame(target)
            }
            guard let actual = window.frame else { return }
            let fitted = Geometry.fit(actual.size, into: target, within: bounds)
            if abs(fitted.minX - actual.minX) > 0.5 || abs(fitted.minY - actual.minY) > 0.5 {
                window.setPosition(fitted.origin)
            }
        }
    }

    private static func matches(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
            && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }
}
