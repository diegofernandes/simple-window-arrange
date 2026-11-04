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
}
