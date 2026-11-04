import AppKit
import ZoneKit

/// Utilitários para converter entre o sistema de coordenadas do Cocoa (NSScreen, origem embaixo)
/// e o da Accessibility API (origem em cima), e para identificar telas de forma estável.
enum Screens {
    /// Altura da tela principal (a que tem a barra de menus e origem em 0,0).
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    /// Área útil (sem barra de menus e Dock) em coordenadas AX.
    static func axVisibleFrame(of screen: NSScreen) -> CGRect {
        Geometry.flipY(screen.visibleFrame, primaryScreenHeight: primaryHeight)
    }

    static func axFrame(of screen: NSScreen) -> CGRect {
        Geometry.flipY(screen.frame, primaryScreenHeight: primaryHeight)
    }

    /// Posição atual do mouse em coordenadas AX.
    static var axMouseLocation: CGPoint {
        Geometry.flipY(NSEvent.mouseLocation, primaryScreenHeight: primaryHeight)
    }

    static func screen(containingCocoaPoint p: CGPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }
    }

    static var screenUnderMouse: NSScreen? {
        screen(containingCocoaPoint: NSEvent.mouseLocation)
    }

    /// Tela que contém o centro de um retângulo AX; se nenhuma contiver, a de maior interseção.
    static func screen(forAXRect r: CGRect) -> NSScreen? {
        let center = CGPoint(x: r.midX, y: r.midY)
        if let s = NSScreen.screens.first(where: { axFrame(of: $0).contains(center) }) {
            return s
        }
        return NSScreen.screens.max { a, b in
            area(axFrame(of: a).intersection(r)) < area(axFrame(of: b).intersection(r))
        }
    }

    private static func area(_ r: CGRect) -> CGFloat {
        r.isNull ? 0 : r.width * r.height
    }

    /// Identificador estável da tela (UUID do display), usado para lembrar o layout de cada monitor.
    static func key(for screen: NSScreen) -> String {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return screen.localizedName
        }
        let displayID = CGDirectDisplayID(number.uint32Value)
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let string = CFUUIDCreateString(nil, uuid) {
            return string as String
        }
        return "display-\(displayID)"
    }

    /// Telas ordenadas da esquerda para a direita, para navegar entre monitores.
    static var orderedScreens: [NSScreen] {
        NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
    }
}
