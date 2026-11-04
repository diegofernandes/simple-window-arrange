import Foundation

/// Layouts prontos que servem como ponto de partida. Todos podem ser editados no editor.
public struct Preset: Identifiable {
    public let id: String
    public let name: String
    public let zones: [Zone]

    public func makeLayout() -> Layout {
        // Novos UUIDs para que cada layout criado a partir do preset seja independente.
        Layout(name: name, zones: zones.map { Zone(x: $0.x, y: $0.y, width: $0.width, height: $0.height) })
    }
}

public enum Presets {
    public static func columns(_ n: Int) -> [Zone] {
        Geometry.split(Zone(x: 0, y: 0, width: 1, height: 1), axis: .vertical, parts: n)
    }

    public static func grid(columns c: Int, rows r: Int) -> [Zone] {
        Geometry.split(Zone(x: 0, y: 0, width: 1, height: 1), axis: .horizontal, parts: r)
            .flatMap { Geometry.split($0, axis: .vertical, parts: c) }
    }

    /// Faixas verticais com larguras proporcionais (ex.: [1, 2, 1]).
    public static func weightedColumns(_ weights: [Double]) -> [Zone] {
        let total = weights.reduce(0, +)
        var x = 0.0
        return weights.map { w in
            defer { x += w / total }
            return Zone(x: x, y: 0, width: w / total, height: 1)
        }
    }

    public static let all: [Preset] = [
        Preset(id: "halves", name: "Metades", zones: columns(2)),
        Preset(id: "thirds", name: "Terços", zones: columns(3)),
        Preset(id: "focus", name: "Foco central (1 · 2 · 1)", zones: weightedColumns([1, 2, 1])),
        Preset(id: "grid2x2", name: "Grade 2 × 2", zones: grid(columns: 2, rows: 2)),
        Preset(id: "quarters", name: "Quatro colunas", zones: columns(4)),
        Preset(id: "main-stack", name: "Principal + pilha à direita",
               zones: [Zone(x: 0, y: 0, width: 2.0 / 3, height: 1)]
                   + Geometry.split(Zone(x: 2.0 / 3, y: 0, width: 1.0 / 3, height: 1), axis: .horizontal, parts: 2)),
        Preset(id: "ultrawide", name: "Ultrawide: laterais divididas + centro",
               zones: Geometry.split(Zone(x: 0, y: 0, width: 0.25, height: 1), axis: .horizontal, parts: 2)
                   + [Zone(x: 0.25, y: 0, width: 0.5, height: 1)]
                   + Geometry.split(Zone(x: 0.75, y: 0, width: 0.25, height: 1), axis: .horizontal, parts: 2)),
    ]
}
