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
    /// - Parameter completion: chamado com o quadro final da janela (coordenadas AX) e o quadro
    ///   da zona, depois de conferido e ajustado.
    func place(_ window: AXWindow, normalized rect: CGRect, on screen: NSScreen,
               completion: ((_ placed: CGRect, _ target: CGRect) -> Void)? = nil) {
        let target = targetFrame(forNormalized: rect, on: screen)
        let bounds = Screens.axVisibleFrame(of: screen).insetBy(dx: config.gap, dy: config.gap)
        window.setFrame(target)

        // Alguns apps aplicam o novo quadro de forma assíncrona, e logo depois de o app ser
        // ativado o sistema às vezes ainda limita o tamanho pela tela antiga. Confere algumas
        // vezes e reaplica enquanto não bater. Para quando bater, quando o app recusar ou na última
        // conferência. Só então ajusta a posição ao tamanho que o app de fato aceitou.
        verify(window, target: target, bounds: bounds, attempt: 0, previous: nil, completion: completion)
    }

    /// Intervalos (em segundos) entre as conferências do quadro após encaixar.
    private static let verifyDelays: [TimeInterval] = [0.1, 0.15, 0.25, 0.4]

    private func verify(_ window: AXWindow, target: CGRect, bounds: CGRect, attempt: Int, previous: CGRect?,
                        completion: ((CGRect, CGRect) -> Void)?) {
        let delays = Self.verifyDelays
        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt]) { [weak self] in
            guard let self, let current = window.frame else { return }
            let settled = Self.matches(current, target)
            // O app recusou se o quadro não mudou depois de reaplicar. Se a janela ficou maior que
            // a zona (tamanho mínimo do app), basta uma vez; se ficou menor (pode ser o sistema
            // ainda limitando pela tela antiga), insiste mais uma vez antes de desistir.
            let unchanged = previous.map { Self.matches($0, current) } ?? false
            let atLeastTarget = current.width >= target.width - 1 && current.height >= target.height - 1
            let refused = unchanged && (atLeastTarget || attempt >= 2)
            if settled || refused || attempt == delays.count - 1 {
                let placed = Self.fit(window, actual: current, target: target, bounds: bounds)
                completion?(placed, target)
                return
            }
            window.setFrame(target)
            self.verify(window, target: target, bounds: bounds, attempt: attempt + 1, previous: current,
                        completion: completion)
        }
    }

    @discardableResult
    private static func fit(_ window: AXWindow, actual: CGRect, target: CGRect, bounds: CGRect) -> CGRect {
        let fitted = Geometry.fit(actual.size, into: target, within: bounds)
        if abs(fitted.minX - actual.minX) > 0.5 || abs(fitted.minY - actual.minY) > 0.5 {
            window.setPosition(fitted.origin)
        }
        return fitted
    }

    private static func matches(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
            && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }
}
