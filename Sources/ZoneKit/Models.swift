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

    /// Menor lado aceito para uma zona lida do disco (normalizado).
    public static let minimumLoadedSize = 0.001

    /// Zona segura para uso depois de lida do disco: `nil` se algum valor não for finito; se
    /// estiver fora de 0...1 ou pequena demais, volta ajustada por `clamped`. Uma zona já
    /// válida volta idêntica, sem nenhum arredondamento.
    public func sanitized() -> Zone? {
        guard x.isFinite, y.isFinite, width.isFinite, height.isFinite else { return nil }
        let tolerance = 1e-6
        let minSize = Self.minimumLoadedSize
        let valid = x >= -tolerance && y >= -tolerance
            && width >= minSize && height >= minSize
            && x + width <= 1 + tolerance && y + height <= 1 + tolerance
        return valid ? self : clamped(minSize: minSize)
    }
}

/// Elemento de lista (ou valor de dicionário) que, se inválido, vira `nil` em vez de invalidar
/// a lista inteira. Usado para que um item corrompido no arquivo não apague os outros.
struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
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

    private enum CodingKeys: String, CodingKey {
        case id, name, zones
    }

    /// Decodificação tolerante: uma zona inválida é descartada sem levar o layout junto, e um
    /// layout sem nome ou sem lista de zonas continua carregando.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let zones = (try? c.decodeIfPresent([Lossy<Zone>].self, forKey: .zones)) ?? []
        self.init(id: try c.decode(UUID.self, forKey: .id),
                  name: (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Layout",
                  zones: zones.compactMap(\.value))
    }

    /// Limites aplicados ao que é lido do disco.
    public static let maxZones = 100
    public static let maxNameLength = 100

    /// Layout seguro para uso depois de lido do disco: zonas ajustadas por `Zone.sanitized`,
    /// sem ids repetidos, no máximo `maxZones`, e nome com no máximo `maxNameLength` caracteres.
    public func sanitized() -> Layout {
        var seen = Set<UUID>()
        var result = self
        result.name = String(name.prefix(Self.maxNameLength))
        result.zones = []
        for zone in zones {
            guard result.zones.count < Self.maxZones else { break }
            guard let safe = zone.sanitized(), seen.insert(safe.id).inserted else { continue }
            result.zones.append(safe)
        }
        return result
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

    /// Só o símbolo da tecla (ex.: "⌥"), para títulos e para a tecla da animação.
    public var symbol: String {
        switch self {
        case .option: return "⌥"
        case .control: return "⌃"
        case .command: return "⌘"
        case .shift: return "⇧"
        }
    }

    /// Nome da tecla falado pelo VoiceOver.
    public var spokenName: String {
        switch self {
        case .option: return "Option"
        case .control: return "Control"
        case .command: return "Command"
        case .shift: return "Shift"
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
        // Um layout, uma atribuição ou um valor avulso inválido é descartado sozinho.
        let layouts = (try? c.decodeIfPresent([Lossy<Layout>].self, forKey: .layouts)) ?? []
        let assignments = (try? c.decodeIfPresent([String: Lossy<UUID>].self, forKey: .screenAssignments)) ?? [:]
        self.init(layouts: layouts.compactMap(\.value),
                  screenAssignments: assignments.compactMapValues(\.value),
                  defaultLayoutID: try? c.decodeIfPresent(UUID.self, forKey: .defaultLayoutID),
                  gap: (try? c.decodeIfPresent(Double.self, forKey: .gap)) ?? 8,
                  dragModifier: (try? c.decodeIfPresent(DragModifier.self, forKey: .dragModifier)) ?? .option,
                  showShortcutHUD: (try? c.decodeIfPresent(Bool.self, forKey: .showShortcutHUD)) ?? true,
                  hasCompletedOnboarding: (try? c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)) ?? false)
    }

    /// Limites aplicados ao que é lido do disco. O espaçamento segue o controle do editor.
    public static let gapRange: ClosedRange<Double> = 0...40
    public static let maxLayouts = 100

    /// Configuração segura para uso depois de lida do disco: espaçamento dentro de `gapRange`,
    /// layouts ajustados por `Layout.sanitized`, sem ids repetidos e no máximo `maxLayouts`.
    /// Uma configuração já válida volta idêntica.
    public func sanitized() -> AppConfig {
        var seen = Set<UUID>()
        var result = self
        result.layouts = []
        for layout in layouts {
            guard result.layouts.count < Self.maxLayouts else { break }
            guard seen.insert(layout.id).inserted else { continue }
            result.layouts.append(layout.sanitized())
        }
        result.gap = gap.isFinite ? min(max(gap, Self.gapRange.lowerBound), Self.gapRange.upperBound) : 8
        if let id = defaultLayoutID, !result.layouts.contains(where: { $0.id == id }) {
            result.defaultLayoutID = result.layouts.first?.id
        }
        return result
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
