import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Uma zona é um retângulo normalizado (0...1) dentro da área útil de uma tela.
/// A origem é o canto superior esquerdo, igual ao sistema de coordenadas da Accessibility API.
public struct Zone: Codable, Hashable, Identifiable {
    public var id: UUID
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(id: UUID = UUID(), x: Double, y: Double, width: Double, height: Double) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(id: UUID = UUID(), rect: CGRect) {
        self.init(id: id, x: Double(rect.minX), y: Double(rect.minY),
                  width: Double(rect.width), height: Double(rect.height))
    }

    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    public var area: Double { width * height }

    /// Garante que a zona fique dentro de 0...1 e com tamanho mínimo.
    public func clamped(minSize: Double = 0.02) -> Zone {
        var z = self
        z.width = min(max(z.width, minSize), 1)
        z.height = min(max(z.height, minSize), 1)
        z.x = min(max(z.x, 0), 1 - z.width)
        z.y = min(max(z.y, 0), 1 - z.height)
        return z
    }
}

extension Zone {
    /// Tolerância para considerar duas zonas na mesma linha (normalizada).
    public static let readingOrderRowTolerance = 0.001

    /// Ordem de leitura: de cima para baixo e, na mesma linha, da esquerda para a direita.
    /// Define os números 1...9 dos atalhos e os números mostrados no editor.
    public static func readingOrder(_ a: Zone, _ b: Zone) -> Bool {
        if abs(a.y - b.y) > readingOrderRowTolerance { return a.y < b.y }
        return a.x < b.x
    }
}

/// Um layout é um conjunto nomeado de zonas.
public struct Layout: Codable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var zones: [Zone]

    public init(id: UUID = UUID(), name: String, zones: [Zone]) {
        self.id = id
        self.name = name
        self.zones = zones
    }

    /// Zonas em ordem de leitura (de cima para baixo, da esquerda para a direita).
    /// É essa ordem que define os números 1...9 usados nos atalhos.
    public var orderedZones: [Zone] {
        zones.sorted(by: Zone.readingOrder)
    }

    public mutating func sortInReadingOrder() {
        zones = orderedZones
    }
}

/// Tecla modificadora que, segurada durante o arraste de uma janela, ativa o encaixe.
public enum DragModifier: String, Codable, CaseIterable {
    case option, control, command, shift

    public var displayName: String {
        switch self {
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .command: return "⌘ Command"
        case .shift: return "⇧ Shift"
        }
    }
}

public struct AppConfig: Codable, Equatable {
    public var layouts: [Layout]
    /// Chave da tela (UUID do display) -> id do layout atribuído.
    public var screenAssignments: [String: UUID]
    /// Layout usado em telas sem atribuição explícita.
    public var defaultLayoutID: UUID?
    /// Espaço em pontos entre as janelas e as bordas da tela.
    public var gap: Double
    public var dragModifier: DragModifier
    /// Mostra o HUD ao usar os atalhos ⌃⌥. Desligado, os erros voltam a tocar o som de alerta.
    public var showShortcutHUD: Bool
    /// A tela de boas-vindas já foi concluída.
    public var hasCompletedOnboarding: Bool

    public init(layouts: [Layout],
                screenAssignments: [String: UUID] = [:],
                defaultLayoutID: UUID? = nil,
                gap: Double = 8,
                dragModifier: DragModifier = .option,
                showShortcutHUD: Bool = true,
                hasCompletedOnboarding: Bool = false) {
        self.layouts = layouts
        self.screenAssignments = screenAssignments
        self.defaultLayoutID = defaultLayoutID ?? layouts.first?.id
        self.gap = gap
        self.dragModifier = dragModifier
        self.showShortcutHUD = showShortcutHUD
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    private enum CodingKeys: String, CodingKey {
        case layouts, screenAssignments, defaultLayoutID, gap, dragModifier
        case showShortcutHUD, hasCompletedOnboarding
    }

    /// Decodificação tolerante: campos ausentes (por exemplo, criados numa versão mais nova do
    /// app, ou que ainda não existiam numa versão antiga) recebem o valor padrão em vez de
    /// invalidar o arquivo inteiro e apagar os layouts do usuário.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let layouts = try c.decodeIfPresent([Layout].self, forKey: .layouts) ?? []
        self.init(layouts: layouts,
                  screenAssignments: try c.decodeIfPresent([String: UUID].self, forKey: .screenAssignments) ?? [:],
                  defaultLayoutID: try c.decodeIfPresent(UUID.self, forKey: .defaultLayoutID),
                  gap: try c.decodeIfPresent(Double.self, forKey: .gap) ?? 8,
                  dragModifier: (try? c.decodeIfPresent(DragModifier.self, forKey: .dragModifier)) ?? .option,
                  showShortcutHUD: (try? c.decodeIfPresent(Bool.self, forKey: .showShortcutHUD)) ?? true,
                  hasCompletedOnboarding: (try? c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)) ?? false)
    }

    public static var `default`: AppConfig {
        AppConfig(layouts: Presets.all.map { $0.makeLayout() })
    }

    /// Layout efetivo de uma tela.
    public func layout(forScreen key: String) -> Layout? {
        if let id = screenAssignments[key], let l = layouts.first(where: { $0.id == id }) {
            return l
        }
        if let id = defaultLayoutID, let l = layouts.first(where: { $0.id == id }) {
            return l
        }
        return layouts.first
    }
}
