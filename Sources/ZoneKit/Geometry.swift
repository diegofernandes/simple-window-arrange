import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public enum SplitAxis {
    /// Divide em colunas (cortes verticais).
    case vertical
    /// Divide em linhas (cortes horizontais).
    case horizontal
}

public enum Geometry {
    static let epsilon = 0.0005

    /// Converte uma zona normalizada no retângulo real (coordenadas da Accessibility API,
    /// origem no canto superior esquerdo) dentro de `area`, aplicando o espaçamento `gap`.
    /// Bordas internas recebem metade do gap de cada lado; bordas externas recebem o gap inteiro,
    /// assim o espaço entre janelas e entre janela e borda da tela fica igual.
    public static func frame(for zone: Zone, in area: CGRect, gap: Double) -> CGRect {
        frame(forNormalized: zone.rect, in: area, gap: gap)
    }

    public static func frame(forNormalized r: CGRect, in area: CGRect, gap: Double) -> CGRect {
        let w = Double(area.width), h = Double(area.height)
        let minX = Double(area.minX) + Double(r.minX) * w
        let minY = Double(area.minY) + Double(r.minY) * h
        let maxX = Double(area.minX) + Double(r.maxX) * w
        let maxY = Double(area.minY) + Double(r.maxY) * h

        let half = gap / 2
        let left = Double(r.minX) <= epsilon ? gap : half
        let top = Double(r.minY) <= epsilon ? gap : half
        let right = Double(r.maxX) >= 1 - epsilon ? gap : half
        let bottom = Double(r.maxY) >= 1 - epsilon ? gap : half

        let width = max(maxX - minX - left - right, 1)
        let height = max(maxY - minY - top - bottom, 1)
        return CGRect(x: (minX + left).rounded(), y: (minY + top).rounded(),
                      width: width.rounded(), height: height.rounded())
    }

    /// Ponto absoluto -> ponto normalizado dentro de `area`.
    public static func normalize(_ p: CGPoint, in area: CGRect) -> CGPoint {
        CGPoint(x: (p.x - area.minX) / area.width, y: (p.y - area.minY) / area.height)
    }

    /// Índice (em `zones`) da zona sob o ponto normalizado. Quando zonas se sobrepõem,
    /// a menor vence, para que zonas pequenas "dentro" de grandes continuem acessíveis.
    public static func zoneIndex(at p: CGPoint, in zones: [Zone]) -> Int? {
        var best: (index: Int, area: Double)?
        for (i, z) in zones.enumerated() where z.rect.contains(p) {
            if best == nil || z.area < best!.area {
                best = (i, z.area)
            }
        }
        return best?.index
    }

    /// Menor retângulo que contém todas as zonas (usado para ocupar várias zonas de uma vez).
    public static func union(_ zones: [Zone]) -> CGRect? {
        guard var r = zones.first?.rect else { return nil }
        for z in zones.dropFirst() { r = r.union(z.rect) }
        return r
    }

    /// Inverte o eixo Y entre o sistema do Cocoa (origem embaixo à esquerda da tela principal)
    /// e o da Accessibility API (origem em cima à esquerda). A operação é a própria inversa.
    public static func flipY(_ r: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryScreenHeight - r.maxY, width: r.width, height: r.height)
    }

    public static func flipY(_ p: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: p.x, y: primaryScreenHeight - p.y)
    }

    /// Divide uma zona em `parts` partes iguais.
    public static func split(_ zone: Zone, axis: SplitAxis, parts: Int = 2) -> [Zone] {
        let n = max(parts, 1)
        return (0..<n).map { i in
            switch axis {
            case .vertical:
                let w = zone.width / Double(n)
                return Zone(x: zone.x + w * Double(i), y: zone.y, width: w, height: zone.height)
            case .horizontal:
                let h = zone.height / Double(n)
                return Zone(x: zone.x, y: zone.y + h * Double(i), width: zone.width, height: h)
            }
        }
    }

    /// Posição para uma janela de tamanho `size` (o tamanho que o app de fato aceitou) encaixada
    /// em `target`, sem sair de `bounds` (a área útil do monitor).
    /// Se a janela tiver o tamanho da zona, fica na origem da zona. Se for menor (app de tamanho
    /// fixo, como os Ajustes do Sistema), fica centralizada na zona em cada eixo. Se for maior (largura ou altura mínima
    /// do app), cresce para dentro da tela: alinha à borda externa da zona (a direita, se a zona
    /// está na metade direita do monitor; senão a esquerda; idem para cima/baixo) e depois é
    /// empurrada para dentro de `bounds`.
    public static func fit(_ size: CGSize, into target: CGRect, within bounds: CGRect) -> CGRect {
        func axis(length: CGFloat, zoneMin: CGFloat, zoneMax: CGFloat, zoneMid: CGFloat,
                  boundsMin: CGFloat, boundsMax: CGFloat, boundsMid: CGFloat) -> CGFloat {
            let zoneLength = zoneMax - zoneMin
            var origin = zoneMin
            if length > zoneLength + 0.5 {
                // Maior que a zona: alinha à borda externa.
                if zoneMid > boundsMid { origin = zoneMax - length }
            } else if length < zoneLength - 0.5 {
                // Menor que a zona (app de tamanho fixo): centraliza neste eixo.
                origin = (zoneMin + (zoneLength - length) / 2).rounded()
            }
            // Mantém dentro do monitor; se nem o monitor comporta, prende no início.
            origin = min(origin, boundsMax - length)
            origin = max(origin, boundsMin)
            return origin
        }
        let x = axis(length: size.width, zoneMin: target.minX, zoneMax: target.maxX, zoneMid: target.midX,
                     boundsMin: bounds.minX, boundsMax: bounds.maxX, boundsMid: bounds.midX)
        let y = axis(length: size.height, zoneMin: target.minY, zoneMax: target.maxY, zoneMid: target.midY,
                     boundsMin: bounds.minY, boundsMax: bounds.maxY, boundsMid: bounds.midY)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// A janela passou da zona em mais de `tolerance` pontos em algum eixo (largura ou altura).
    public static func overflows(_ actual: CGRect, target: CGRect, tolerance: CGFloat = 2) -> Bool {
        actual.width > target.width + tolerance || actual.height > target.height + tolerance
    }

    /// Zona (diferente de `excluding`) com a maior área coberta por `rect`. Usada no aviso de
    /// janela maior que a zona ("cobre parte da zona 2"). Retângulos normalizados.
    public static func mostCoveredZoneIndex(by rect: CGRect, in zones: [Zone], excluding: Int) -> Int? {
        var best: (index: Int, area: Double)?
        for (i, z) in zones.enumerated() where i != excluding {
            let inter = z.rect.intersection(rect)
            guard !inter.isNull, inter.width > 0, inter.height > 0 else { continue }
            let area = Double(inter.width * inter.height)
            if best == nil || area > best!.area { best = (i, area) }
        }
        return best?.index
    }

    /// Tamanho de uma miniatura de layout: largura `maxWidth` na proporção do monitor, limitada a
    /// `maxHeight` de altura (monitores em pé ficam mais estreitos).
    public static func thumbnailSize(aspect: Double, maxWidth: Double = 256, maxHeight: Double = 140) -> CGSize {
        let a = aspect > 0 ? aspect : 16.0 / 9.0
        var w = maxWidth, h = maxWidth / a
        if h > maxHeight { h = maxHeight; w = maxHeight * a }
        return CGSize(width: w.rounded(), height: h.rounded())
    }

    /// Índice da zona que melhor corresponde a um retângulo (por exemplo, o quadro atual de uma
    /// janela já normalizado). Usa a maior área de interseção relativa.
    public static func bestMatchingZoneIndex(for r: CGRect, in zones: [Zone]) -> Int? {
        var best: (index: Int, score: Double)?
        for (i, z) in zones.enumerated() {
            let inter = z.rect.intersection(r)
            guard !inter.isNull, inter.width > 0, inter.height > 0 else { continue }
            let interArea = Double(inter.width * inter.height)
            let unionArea = z.area + Double(r.width * r.height) - interArea
            let score = interArea / max(unionArea, .leastNonzeroMagnitude)
            if best == nil || score > best!.score { best = (i, score) }
        }
        return best?.index
    }
}

/// Grade usada pelo editor para desenhar zonas alinhadas.
public struct GridSpec: Codable, Hashable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = max(columns, 1)
        self.rows = max(rows, 1)
    }

    /// Cria uma zona alinhada à grade a partir de dois pontos normalizados (início e fim do arraste).
    /// A zona sempre cobre ao menos uma célula.
    public func zone(from a: CGPoint, to b: CGPoint) -> Zone {
        let cw = 1.0 / Double(columns), rh = 1.0 / Double(rows)
        func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
        let x0 = clamp(Double(min(a.x, b.x))), x1 = clamp(Double(max(a.x, b.x)))
        let y0 = clamp(Double(min(a.y, b.y))), y1 = clamp(Double(max(a.y, b.y)))

        // Pequena tolerância para erros de ponto flutuante (ex.: 0.9 / 0.1 = 9.000000000000002).
        let tol = 1e-9
        var c0 = Int((x0 / cw + tol).rounded(.down)), c1 = Int((x1 / cw - tol).rounded(.up))
        var r0 = Int((y0 / rh + tol).rounded(.down)), r1 = Int((y1 / rh - tol).rounded(.up))
        c0 = min(max(c0, 0), columns - 1); r0 = min(max(r0, 0), rows - 1)
        c1 = min(max(c1, c0 + 1), columns); r1 = min(max(r1, r0 + 1), rows)

        return Zone(x: Double(c0) * cw, y: Double(r0) * rh,
                    width: Double(c1 - c0) * cw, height: Double(r1 - r0) * rh)
    }
}
