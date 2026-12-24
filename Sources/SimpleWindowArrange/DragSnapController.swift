import AppKit
import ZoneKit

/// Encaixe por arraste: ao arrastar uma janela segurando a tecla modificadora configurada
/// (⌥ por padrão), as zonas aparecem na tela e, ao soltar o mouse, a janela ocupa a zona
/// destacada. Segurando também ⇧, a janela ocupa todas as zonas entre a primeira zona
/// em que o cursor passou e a atual.
final class DragSnapController {
    private let state: AppState
    private let overlay = ZoneOverlayController()
    private var monitors: [Any] = []

    /// Janela sob o cursor e seu quadro no momento em que a tecla de encaixe apareceu no arraste.
    private var candidate: (window: AXWindow, initialFrame: CGRect)?
    /// `true` depois de procurar a janela neste arraste, tenha achado ou não.
    private var lookedUpCandidate = false
    /// `true` depois que confirmamos que a janela está sendo movida (não redimensionada,
    /// nem um arraste de seleção de texto).
    private var windowIsMoving = false
    private var target: (screen: NSScreen, rect: CGRect)?
    /// Zona onde o modo "abranger várias zonas" (⇧) começou.
    private var spanAnchor: (screen: NSScreen, zone: Zone)?

    init(state: AppState) {
        self.state = state
    }

    func start() {
        stop()
        let handlers: [(NSEvent.EventTypeMask, (NSEvent) -> Void)] = [
            (.leftMouseDown, { [weak self] _ in self?.mouseDown() }),
            (.leftMouseDragged, { [weak self] e in self?.update(flags: e.modifierFlags) }),
            (.flagsChanged, { [weak self] e in self?.update(flags: e.modifierFlags) }),
            (.leftMouseUp, { [weak self] _ in self?.mouseUp() }),
        ]
        for (mask, handler) in handlers {
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) {
                monitors.append(monitor)
            }
        }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        reset()
    }

    private var modifierFlag: NSEvent.ModifierFlags {
        switch state.config.dragModifier {
        case .option: return .option
        case .control: return .control
        case .command: return .command
        case .shift: return .shift
        }
    }

    private func mouseDown() {
        // Um clique comum não consulta a Accessibility API: a janela sob o cursor só é
        // procurada quando a tecla de encaixe aparece durante um arraste (`lookUpCandidate`).
        reset()
    }

    /// Procura, uma única vez por arraste, a janela sob o cursor e guarda o quadro dela.
    /// É a partir desse quadro que se confirma que a janela está sendo movida.
    private func lookUpCandidate() {
        guard !lookedUpCandidate else { return }
        lookedUpCandidate = true
        guard AXWindow.isTrusted,
              let window = AXWindow.at(Screens.axMouseLocation),
              let frame = window.frame else { return }
        candidate = (window, frame)
    }

    private func update(flags: NSEvent.ModifierFlags) {
        guard NSEvent.pressedMouseButtons & 1 == 1 else { return }

        guard flags.contains(modifierFlag) else {
            // Soltou a tecla no meio do arraste: esconde as zonas, a janela fica onde o usuário deixar.
            if target != nil { overlay.hide() }
            target = nil
            spanAnchor = nil
            return
        }

        lookUpCandidate()
        guard let candidate else { return }

        if !windowIsMoving {
            guard let frame = candidate.window.frame else { return }
            let moved = abs(frame.minX - candidate.initialFrame.minX) > 2
                || abs(frame.minY - candidate.initialFrame.minY) > 2
            let resized = abs(frame.width - candidate.initialFrame.width) > 1
                || abs(frame.height - candidate.initialFrame.height) > 1
            guard moved, !resized else { return }
            windowIsMoving = true
            state.cancelPlacement(of: candidate.window)
        }

        guard let screen = Screens.screenUnderMouse, let layout = state.layout(for: screen) else {
            target = nil
            overlay.show(state: state, highlight: nil)
            return
        }
        let zones = layout.orderedZones
        let point = Geometry.normalize(Screens.axMouseLocation, in: Screens.axVisibleFrame(of: screen))
        guard let index = Geometry.zoneIndex(at: point, in: zones) else {
            target = nil
            overlay.show(state: state, highlight: nil)
            return
        }
        let zone = zones[index]

        var rect = zone.rect
        if flags.contains(.shift) && modifierFlag != .shift {
            if let anchor = spanAnchor, anchor.screen == screen {
                rect = Geometry.union([anchor.zone, zone]) ?? zone.rect
            } else {
                spanAnchor = (screen, zone)
            }
        } else {
            spanAnchor = nil
        }

        target = (screen, rect)
        overlay.show(state: state, highlight: target)
    }

    private func mouseUp() {
        defer { reset() }
        guard windowIsMoving, let candidate, let target else { return }
        let state = self.state
        // Pequeno atraso: deixa o sistema terminar o arraste antes de reposicionar.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            state.place(candidate.window, normalized: target.rect, on: target.screen)
        }
    }

    private func reset() {
        candidate = nil
        lookedUpCandidate = false
        windowIsMoving = false
        target = nil
        spanAnchor = nil
        overlay.hide()
    }
}
