import AppKit
import ApplicationServices

/// Envelope fino sobre um `AXUIElement` que representa uma janela de outro app.
/// Todas as coordenadas seguem a Accessibility API: origem no canto superior esquerdo da tela principal.
struct AXWindow: Hashable {
    let element: AXUIElement

    // Dois `AXUIElement` obtidos em momentos diferentes para a mesma janela são iguais por `CFEqual`.
    static func == (a: AXWindow, b: AXWindow) -> Bool { CFEqual(a.element, b.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Pede a permissão de Acessibilidade (mostra o alerta do sistema se ainda não foi concedida).
    @discardableResult
    static func requestTrust() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Tempo máximo de espera por uma resposta de outro app.
    static let messagingTimeout: Float = 0.25

    /// Define o tempo máximo de espera para todas as chamadas da Accessibility API deste
    /// processo (é o que o elemento "system wide" significa aqui). Sem isso vale o padrão do
    /// sistema, de vários segundos, e um app travado seguraria os atalhos e a interface.
    static func configureMessagingTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    /// Janela em foco do app ativo.
    static func focused() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXWindow(element: value as! AXUIElement)
    }

    /// Janela sob um ponto da tela (coordenadas AX).
    static func at(_ point: CGPoint) -> AXWindow? {
        let systemWide = AXUIElementCreateSystemWide()
        // O tempo máximo de espera é definido na inicialização (`configureMessagingTimeout`).
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              let hit else { return nil }

        if stringAttribute(hit, kAXRoleAttribute) == (kAXWindowRole as String) {
            return AXWindow(element: hit)
        }
        var window: CFTypeRef?
        if AXUIElementCopyAttributeValue(hit, kAXWindowAttribute as CFString, &window) == .success,
           let window, CFGetTypeID(window) == AXUIElementGetTypeID() {
            return AXWindow(element: window as! AXUIElement)
        }
        return nil
    }

    /// Nome do app dono da janela (ex.: "Safari").
    var appName: String? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.localizedName
    }

    var frame: CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(), CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &origin)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        return CGRect(origin: origin, size: size)
    }

    /// Move e redimensiona a janela.
    /// Ordem tamanho → posição → tamanho: o macOS limita o tamanho pela tela onde a janela está
    /// no momento. O primeiro ajuste de tamanho, ainda na tela de origem, evita que uma janela
    /// grande seja cortada ou empurrada ao entrar numa tela menor; o último, já na tela de
    /// destino, aplica o tamanho que a tela de origem não comportava (ex.: altura maior).
    func setFrame(_ rect: CGRect) {
        withEnhancedUserInterfaceDisabled {
            setSize(rect.size)
            setPosition(rect.origin)
            setSize(rect.size)
        }
    }

    /// Alguns apps (quando há tecnologia assistiva ativa) ligam `AXEnhancedUserInterface`, que
    /// anima e às vezes ignora mudanças de tamanho/posição. Desliga durante o ajuste e restaura.
    private func withEnhancedUserInterfaceDisabled(_ body: () -> Void) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { body(); return }
        let app = AXUIElementCreateApplication(pid)
        let attribute = "AXEnhancedUserInterface" as CFString
        var value: CFTypeRef?
        let wasEnabled = AXUIElementCopyAttributeValue(app, attribute, &value) == .success
            && (value as? Bool) == true
        if wasEnabled { AXUIElementSetAttributeValue(app, attribute, kCFBooleanFalse) }
        body()
        if wasEnabled { AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue) }
    }

    func setPosition(_ point: CGPoint) {
        var p = point
        if let value = AXValueCreate(.cgPoint, &p) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        }
    }

    private func setSize(_ size: CGSize) {
        var s = size
        if let value = AXValueCreate(.cgSize, &s) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
    }

    private static func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
