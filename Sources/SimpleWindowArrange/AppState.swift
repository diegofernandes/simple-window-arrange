import AppKit
import Combine
import ZoneKit

/// Estado central do app: configuração carregada do disco e persistida após cada mudança.
final class AppState: ObservableObject {
    @Published var config: AppConfig {
        didSet {
            guard config != oldValue else { return }
            if config.dragModifier != oldValue.dragModifier { refreshNativeTilingConflict() }
            scheduleSave()
        }
    }

    /// A tecla de arraste é ⌥ e o encaixe nativo do macOS 15+ também usa ⌥ (ver `NativeTiling`).
    /// Atualizada por `refreshNativeTilingConflict()` ao abrir o menu, o editor e as boas-vindas,
    /// ao voltar de outro app (ex.: Ajustes do Sistema) e ao trocar a tecla.
    @Published private(set) var nativeTilingConflict = false

    let store: ConfigStore

    /// Espera depois da última mudança antes de gravar. Digitar um nome ou arrastar o
    /// espaçamento muda a configuração muitas vezes por segundo; só a última vai para o disco.
    private static let saveDelay: TimeInterval = 0.4
    private var pendingSave: DispatchWorkItem?

    init(store: ConfigStore = ConfigStore(url: ConfigStore.defaultURL)) {
        self.store = store
        var config = store.load()
        // Instalação nova: no macOS 15+ com o encaixe nativo por ⌥ ligado, começa com ⌃.
        // Gravada já, para valer como escolha do usuário mesmo que a opção do sistema mude depois.
        let isFreshInstall = !FileManager.default.fileExists(atPath: store.url.path)
        if isFreshInstall {
            config.dragModifier = NativeTilingCheck.initialDragModifier
        }
        self.config = config
        if isFreshInstall { scheduleSave() }
        refreshNativeTilingConflict()
    }

    func refreshNativeTilingConflict() {
        let now = NativeTilingCheck.conflicts(with: config.dragModifier)
        if nativeTilingConflict != now { nativeTilingConflict = now }
    }

    func layout(for screen: NSScreen) -> Layout? {
        config.layout(forScreen: Screens.key(for: screen))
    }

    func assign(layoutID: UUID, toScreenKey key: String) {
        config.screenAssignments[key] = layoutID
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.saveDelay, execute: work)
    }

    /// Grava agora o que estiver pendente (também chamado ao sair do app).
    func flush() {
        guard let work = pendingSave else { return }
        work.cancel()
        pendingSave = nil
        do {
            try store.save(config)
        } catch {
            NSLog("SimpleWindowArrange: falha ao salvar configuração: \(error)")
        }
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
        // Um encaixe novo da mesma janela cancela a conferência do anterior, que senão puxaria a
        // janela de volta para a zona antiga.
        let token = placements.begin(window)
        window.setFrame(target)

        // Alguns apps aplicam o novo quadro de forma assíncrona, e logo depois de o app ser
        // ativado o sistema às vezes ainda limita o tamanho pela tela antiga. Confere algumas
        // vezes e reaplica enquanto não bater. Para quando bater, quando o app recusar ou na última
        // conferência. Só então ajusta a posição ao tamanho que o app de fato aceitou.
        verify(window, token: token, target: target, bounds: bounds, attempt: 0, previous: nil, completion: completion)
    }

    /// Para de conferir o último encaixe da janela (ex.: a pessoa começou a arrastá-la de novo).
    func cancelPlacement(of window: AXWindow) {
        placements.cancel(window)
    }

    /// Encaixes ainda em conferência, por janela.
    private var placements = LatestOperation<AXWindow>()

    /// Intervalos (em segundos) entre as conferências do quadro após encaixar.
    private static let verifyDelays: [TimeInterval] = [0.1, 0.15, 0.25, 0.4]

    private func verify(_ window: AXWindow, token: Int, target: CGRect, bounds: CGRect, attempt: Int, previous: CGRect?,
                        completion: ((CGRect, CGRect) -> Void)?) {
        let delays = Self.verifyDelays
        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt]) { [weak self] in
            guard let self, self.placements.isCurrent(token, for: window) else { return }
            let isLast = attempt == delays.count - 1
            guard let current = window.frame else {
                // Leitura AX falhou: conta como uma tentativa. Na última, termina com o último
                // quadro conhecido (ou com a zona), para o resultado (ex.: aviso de janela maior
                // que a zona) não se perder.
                if isLast {
                    self.placements.finish(token, for: window)
                    let placed = previous.map { Self.fit(window, actual: $0, target: target, bounds: bounds) } ?? target
                    completion?(placed, target)
                } else {
                    self.verify(window, token: token, target: target, bounds: bounds, attempt: attempt + 1,
                                previous: previous, completion: completion)
                }
                return
            }
            let settled = Self.matches(current, target)
            // O app recusou se o quadro não mudou depois de reaplicar. Se a janela ficou maior que
            // a zona (tamanho mínimo do app), basta uma vez; se ficou menor (pode ser o sistema
            // ainda limitando pela tela antiga), insiste mais uma vez antes de desistir.
            let unchanged = previous.map { Self.matches($0, current) } ?? false
            let atLeastTarget = current.width >= target.width - 1 && current.height >= target.height - 1
            let refused = unchanged && (atLeastTarget || attempt >= 2)
            if settled || refused || isLast {
                self.placements.finish(token, for: window)
                let placed = Self.fit(window, actual: current, target: target, bounds: bounds)
                completion?(placed, target)
                return
            }
            window.setFrame(target)
            self.verify(window, token: token, target: target, bounds: bounds, attempt: attempt + 1,
                        previous: current, completion: completion)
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
