import AppKit
import ZoneKit

/// Camada transparente desenhada sobre cada tela durante o arraste, mostrando as zonas
/// do layout e destacando onde a janela vai cair.
final class ZoneOverlayController {
    private var panels: [String: NSPanel] = [:]
    private var views: [String: ZoneOverlayView] = [:]

    /// Mostra (ou atualiza) as zonas em todas as telas.
    /// - Parameter highlight: tela e retângulo normalizado a destacar.
    func show(state: AppState, highlight: (screen: NSScreen, rect: CGRect)?) {
        var seen = Set<String>()
        for screen in NSScreen.screens {
            let key = Screens.key(for: screen)
            seen.insert(key)
            let panel = panels[key] ?? makePanel()
            panels[key] = panel
            let view = views[key] ?? ZoneOverlayView()
            if views[key] == nil {
                views[key] = view
                panel.contentView = view
            }
            if panel.frame != screen.visibleFrame {
                panel.setFrame(screen.visibleFrame, display: false)
            }
            view.zones = state.layout(for: screen)?.orderedZones ?? []
            view.gap = state.config.gap
            view.highlight = (highlight?.screen == screen) ? highlight?.rect : nil
            view.needsDisplay = true
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        // Telas desconectadas.
        for key in panels.keys where !seen.contains(key) {
            panels[key]?.orderOut(nil)
            panels[key] = nil
            views[key] = nil
        }
    }

    func hide() {
        panels.values.forEach { $0.orderOut(nil) }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}

final class ZoneOverlayView: NSView {
    var zones: [Zone] = []
    var gap: Double = 8
    var highlight: CGRect?

    // Origem em cima à esquerda, igual às zonas normalizadas.
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.12).setFill()
        bounds.fill()

        let accent = NSColor.controlAccentColor
        for (i, zone) in zones.enumerated() {
            let r = Geometry.frame(for: zone, in: bounds, gap: gap)
            let path = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
            NSColor.white.withAlphaComponent(0.10).setFill()
            path.fill()
            accent.withAlphaComponent(0.55).setStroke()
            path.lineWidth = 2
            path.stroke()
            drawLabel("\(i + 1)", in: r, color: NSColor.white.withAlphaComponent(0.8))
        }

        if let highlight {
            let r = Geometry.frame(forNormalized: highlight, in: bounds, gap: gap)
            let path = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
            accent.withAlphaComponent(0.35).setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = 4
            path.stroke()
        }
    }

    private func drawLabel(_ text: String, in rect: CGRect, color: NSColor) {
        let size = min(max(min(rect.width, rect.height) * 0.18, 18), 64)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold),
            .foregroundColor: color,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let s = str.size()
        str.draw(at: CGPoint(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2))
    }
}
