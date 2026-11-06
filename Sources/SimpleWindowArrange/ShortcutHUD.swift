import AppKit
import SwiftUI
import ZoneKit

/// HUD dos atalhos ⌃⌥: um painel no estilo do HUD de volume do macOS, com a miniatura do
/// layout, a zona de destino acesa e um texto curto. Aparece no monitor onde a janela termina.
/// Com o ajuste "Mostrar HUD ao usar atalhos" desligado, os erros voltam a tocar o som de alerta.
final class ShortcutHUD: SnapFeedback {
    private let state: AppState
    private let fallback = BeepFeedback()

    private var panel: NSPanel?
    private var background: NSVisualEffectView?
    private var hosting: NSHostingView<HUDView>?
    private var hideWork: DispatchWorkItem?
    private var modifierPoll: Timer?

    /// Largura do painel e do conteúdo.
    static let width: CGFloat = 300
    private static let cornerRadius: CGFloat = 20

    init(state: AppState) {
        self.state = state
    }

    func report(_ event: SnapEvent) {
        guard state.config.showShortcutHUD else {
            fallback.report(event)
            return
        }
        guard let content = HUDContent(event: event, state: state) else { return }
        show(content, on: content.screen ?? Screens.screenUnderMouse ?? NSScreen.main)
        announce(content)
    }

    // MARK: - Painel

    private func show(_ content: HUDContent, on screen: NSScreen?) {
        guard let screen else { return }
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let view = HUDView(content: content)
        if let hosting {
            hosting.rootView = view
        } else {
            let hosting = NSHostingView(rootView: view)
            panel.contentView?.addSubview(hosting)
            self.hosting = hosting
        }
        applyBackgroundStyle()

        // Tamanho: largura fixa, altura do conteúdo.
        let height = ceil(hosting?.fittingSize.height ?? 200)
        let size = CGSize(width: Self.width, height: height)
        hosting?.frame = CGRect(origin: .zero, size: size)
        background?.frame = CGRect(origin: .zero, size: size)
        background?.maskImage = Self.roundedMask(size: size, radius: Self.cornerRadius)
        panel.contentView?.layer?.cornerRadius = Self.cornerRadius

        // Centro horizontal do monitor, a 22% da altura a partir de baixo (como o HUD de volume).
        let frame = screen.frame
        let origin = CGPoint(x: (frame.midX - size.width / 2).rounded(),
                             y: (frame.minY + frame.height * 0.22).rounded())
        panel.setFrame(CGRect(origin: origin, size: size), display: true)

        // Um atalho novo substitui o conteúdo e reinicia o tempo.
        hideWork?.cancel()
        modifierPoll?.invalidate()
        let wasVisible = panel.isVisible && panel.alphaValue > 0.99
        panel.orderFrontRegardless()
        if wasVisible || Self.reduceMotion {
            panel.alphaValue = 1
        } else {
            panel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
        scheduleHide(after: content.isError ? 1.5 : 0.7)
    }

    /// Enquanto ⌃⌥ estiver pressionado (ex.: percorrendo zonas com ⌃⌥←/→), o HUD fica aberto;
    /// o tempo só começa a contar quando as teclas são soltas.
    private func scheduleHide(after delay: TimeInterval) {
        if Self.shortcutModifiersHeld {
            modifierPoll = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
                guard !Self.shortcutModifiersHeld else { return }
                timer.invalidate()
                self?.scheduleHide(after: delay)
            }
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func hide() {
        guard let panel else { return }
        if Self.reduceMotion {
            panel.orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // Só esconde se nenhum atalho novo reabriu o HUD durante o fade.
            guard let self, let panel = self.panel, panel.alphaValue < 0.01 else { return }
            panel.orderOut(nil)
        })
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: Self.width, height: 200),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let container = NSView(frame: panel.contentLayoutRect)
        container.wantsLayer = true
        container.layer?.masksToBounds = true
        let effect = NSVisualEffectView(frame: container.bounds)
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        container.addSubview(effect)
        panel.contentView = container
        background = effect
        return panel
    }

    /// Com Reduzir transparência, fundo cinza-escuro sólido em vez do material translúcido.
    private func applyBackgroundStyle() {
        let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        background?.isHidden = solid
        panel?.contentView?.layer?.backgroundColor = solid
            ? NSColor(srgbRed: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255, alpha: 1).cgColor
            : NSColor.clear.cgColor
    }

    private func announce(_ content: HUDContent) {
        let text = content.subtitle.isEmpty ? content.title : "\(content.title). \(content.subtitle)"
        NSAccessibility.post(element: NSApp as Any,
                             notification: .announcementRequested,
                             userInfo: [.announcement: text,
                                        .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private static var shortcutModifiersHeld: Bool {
        NSEvent.modifierFlags.contains([.control, .option])
    }

    private static func roundedMask(size: CGSize, radius: CGFloat) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

// MARK: - Conteúdo

/// O que o HUD mostra para um evento: miniatura, título e subtítulo.
struct HUDContent {
    var screen: NSScreen?
    var zones: [Zone]
    /// Zonas acesas (índices em `zones`).
    var highlighted: Set<Int>
    var aspect: CGFloat
    var title: String
    var subtitle: String
    var isError: Bool
    /// Contorno tracejado com o tamanho real da janela (normalizado), no aviso de janela maior que a zona.
    var windowOutline: CGRect?

    init?(event: SnapEvent, state: AppState) {
        // Inicializador delegante: cada caso chama `self.init(screen:layout:state:)` antes de mexer
        // em qualquer propriedade.
        switch event {
        case let .snapped(index, layout, screen):
            self.init(screen: screen, layout: layout, state: state)
            highlighted = [index]
            title = "Zona \(index + 1)"
            subtitle = "\(layout.name) · \(screen.localizedName)"

        case let .tooLarge(index, layout, screen, appName, needed, neighbor, windowRect):
            self.init(screen: screen, layout: layout, state: state)
            highlighted = [index]
            windowOutline = windowRect
            title = "Zona \(index + 1)"
            subtitle = "\(appName) precisa de \(needed) pt e cobre parte da zona \(neighbor + 1)"

        case let .filled(layout, screen):
            self.init(screen: screen, layout: layout, state: state)
            highlighted = Set(zones.indices)
            title = "Tela inteira"
            subtitle = screen.localizedName

        case let .moved(layout, screen):
            self.init(screen: screen, layout: layout, state: state)
            title = screen.localizedName
            subtitle = layout?.name ?? ""

        case let .noSuchZone(requested, layout, screen):
            self.init(screen: screen, layout: layout, state: state)
            let count = layout.zones.count
            title = "Não há zona \(requested)"
            subtitle = count == 1
                ? "Este layout tem 1 zona. Use ⌃⌥ 1."
                : "Este layout tem \(count) zonas. Use ⌃⌥ 1 a ⌃⌥ \(min(count, 9))."

        case let .noFocusedWindow(screen):
            self.init(screen: screen, layout: nil, state: state)
            title = "Nenhuma janela selecionada"
            subtitle = "Clique numa janela e tente de novo."

        case let .noPermission(screen):
            self.init(screen: screen, layout: nil, state: state)
            title = "Permissão necessária"
            subtitle = "Abra o menu do app para conceder acesso."

        case let .noOtherScreen(screen):
            self.init(screen: screen, layout: nil, state: state)
            title = "Só há um monitor"
            subtitle = "Conecte outro monitor para usar ⌃⌥⇧ ← →."

        case let .emptyLayout(layout, screen):
            self.init(screen: screen, layout: layout, state: state)
            title = "Este layout não tem zonas"
            subtitle = "Desenhe zonas em Editar layouts…"
        }
        isError = event.isError
        if isError { highlighted = [] }
    }

    /// Base comum: monitor, zonas do layout (o do monitor, se não vier um) e proporção.
    private init(screen: NSScreen?, layout: ZoneKit.Layout?, state: AppState) {
        self.screen = screen
        let effective = layout ?? screen.flatMap { state.layout(for: $0) }
        zones = effective?.orderedZones ?? []
        let size = screen?.visibleFrame.size ?? CGSize(width: 16, height: 9)
        aspect = size.height > 0 ? size.width / size.height : 16.0 / 9.0
        highlighted = []
        title = ""
        subtitle = ""
        isError = false
        windowOutline = nil
    }
}

// MARK: - Visual

struct HUDView: View {
    let content: HUDContent

    var body: some View {
        VStack(spacing: 14) {
            let size = Geometry.thumbnailSize(aspect: Double(content.aspect))
            HUDThumbnail(content: content)
                .frame(width: size.width, height: size.height)
                .opacity(content.isError ? 0.6 : 1)
            VStack(spacing: 2) {
                // Altura fixa por monitor: título sempre em uma linha e subtítulo sempre com
                // duas linhas reservadas (texto no topo, reticências se passar). Só a miniatura
                // muda a altura, de um monitor para outro.
                Text(content.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(content.subtitle.isEmpty ? " " : content.subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.65))
                    .lineLimit(2, reservesSpace: true)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
            .multilineTextAlignment(.center)
        }
        .foregroundColor(.white)
        .padding(22)
        .frame(width: ShortcutHUD.width)
    }
}

private struct HUDThumbnail: View {
    let content: HUDContent

    var body: some View {
        GeometryReader { geo in
            let inner = CGRect(x: 4, y: 4, width: geo.size.width - 8, height: geo.size.height - 8)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06))

                ForEach(Array(content.zones.enumerated()), id: \.element.id) { item in
                    let lit = content.highlighted.contains(item.offset)
                    let r = scaled(item.element.rect, in: inner).insetBy(dx: 2, dy: 2)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(lit ? Color.accentColor : Color.white.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.white.opacity(lit ? 0.9 : 0), lineWidth: 2)
                        )
                        .overlay(
                            Group {
                                if !content.isError {
                                    Text("\(item.offset + 1)")
                                        .font(.system(size: lit ? 14 : 12, weight: lit ? .bold : .semibold))
                                        .foregroundColor(.white.opacity(lit ? 1 : 0.75))
                                }
                            }
                        )
                        .frame(width: max(r.width, 1), height: max(r.height, 1))
                        .position(x: r.midX, y: r.midY)
                }

                if let outline = content.windowOutline {
                    let r = scaled(outline, in: inner).insetBy(dx: 2, dy: 2)
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.white.opacity(0.95), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: max(r.width, 1), height: max(r.height, 1))
                        .position(x: r.midX, y: r.midY)
                }
            }
        }
    }

    private func scaled(_ r: CGRect, in area: CGRect) -> CGRect {
        CGRect(x: area.minX + r.minX * area.width, y: area.minY + r.minY * area.height,
               width: r.width * area.width, height: r.height * area.height)
    }
}
