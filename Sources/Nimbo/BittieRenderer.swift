import SwiftUI
import NimboCore

/// Bittie: o segundo mascote do Nimbo, um bichinho de 8 bits com antena.
/// Mesmos humores, cutucada, olhar e temas de cor do Nimbo, mas desenhado numa grade de 22 × 22 pixels
/// com movimento em passos inteiros, como num console antigo. Na notch (22 pt), cada pixel
/// do desenho vale exatamente 1 pt. Original, feito em código, sem imagens externas.
struct BittieRenderer {
    let mood: MascotMood
    let t: Double
    let poked: Bool
    let look: CGVector
    let accent: AccentTheme

    static let grid = 22

    private typealias Cell = (x: Int, y: Int)

    // MARK: Paleta (poucas cores, como no 8 bits)

    private static let ink = Color(white: 0.08)
    private static let orange = Color(red: 1, green: 0.66, blue: 0.3)
    private static let gold = Color(red: 1, green: 0.86, blue: 0.4)
    private static let rainBlue = Color(red: 0.55, green: 0.72, blue: 1)
    private static let storm = Color(red: 0.42, green: 0.45, blue: 0.53)

    /// Cor de destaque do tema (sombra, bochechas, pés e efeitos).
    private var mint: Color { accent.color }
    private var isError: Bool { mood == .error }
    private var bodyColor: Color { isError ? Color(red: 0.62, green: 0.66, blue: 0.74) : Color(white: 0.95) }
    private var shadeColor: Color { isError ? Color(red: 0.48, green: 0.52, blue: 0.6) : accent.shade }
    private var footColor: Color { isError ? Color(red: 0.4, green: 0.43, blue: 0.5) : accent.deep }

    // MARK: Desenho

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        canvas.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        let pen = PixelPen(canvas: canvas, cell: side / CGFloat(Self.grid))

        drawGround(pen)
        drawBehind(pen)

        let pose = self.pose
        let shifted = pen.offset(pose.dx, pose.dy)
        drawBody(shifted, widen: pose.widen, top: pose.top)
        drawFace(shifted)

        drawFront(pen)
    }

    // MARK: Pose (deslocamento e "squash" em pixels inteiros)

    private struct Pose {
        var dx = 0, dy = 0
        /// Pixels extras de cada lado (positivo achata, negativo estica).
        var widen = 0
        /// Linha do topo da cabeça; a base fica sempre na linha 17.
        var top = 8
    }

    private var pose: Pose {
        if poked { return Pose(widen: 1, top: 9) }
        switch mood {
        case .idle:
            return Pose(dy: sin(t * 2 + .pi) > 0.7 ? -1 : 0)
        case .sleeping:
            return Pose(dy: 1, top: sin(t * 0.9) > 0 ? 9 : 8)
        case .thinking:
            return Pose(dy: sin(t * 1.6) > 0.5 ? -1 : 0)
        case .typing:
            return Pose(dy: abs(sin(t * 12)) > 0.8 ? -1 : 0)
        case .juggling:
            return Pose(dx: Int((sin(t * 3) * 1.4).rounded()), dy: sin(t * 6) > 0.6 ? -1 : 0)
        case .compacting:
            return (sin(t * 3.2) + 1) / 2 > 0.5 ? Pose(widen: -1, top: 7) : Pose()
        case .attention:
            let shaking = fmod(t, 1.6) < 0.45
            return Pose(dx: shaking ? (sin(t * 28) >= 0 ? 1 : -1) : 0)
        case .error:
            return Pose(dy: 1, top: 9)
        case .happy:
            let jump = jumpHeight
            return jump == 0 ? Pose(widen: 1, top: 9) : Pose(dy: -jump)
        }
    }

    private var jumpHeight: Int { Int((abs(sin(t * 4.5)) * 3.4).rounded(.down)) }

    // MARK: Corpo

    private func drawBody(_ pen: PixelPen, widen w: Int, top: Int) {
        let left = 5 - w, right = 16 + w
        var fill: [Cell] = [], shade: [Cell] = []
        for y in top...17 {
            let inset: Int
            switch y {
            case top, 17: inset = 2
            case top + 1, 16: inset = 1
            default: inset = 0
            }
            for x in (left + inset)...(right - inset) {
                // Sombra: a coluna da direita e as duas linhas de baixo.
                if y >= 16 || x == right - inset { shade.append((x, y)) } else { fill.append((x, y)) }
            }
        }
        pen.fill(fill, bodyColor)
        pen.fill(shade, shadeColor)
        // Brilho no canto de cima, à esquerda.
        pen.fill([(left + 2, top + 1), (left + 1, top + 2)], .white)
        // Pés.
        pen.fill([(7, 18), (8, 18), (13, 18), (14, 18)], footColor)
        // Antena com a luz na ponta.
        pen.fill([(13, top - 1), (13, top - 2)], shadeColor)
        pen.fill([(13, top - 3)], antennaLight)
    }

    private var antennaLight: Color {
        switch mood {
        case .thinking: sin(t * 4) > 0 ? mint : .white
        case .typing: Int(t * 9) % 2 == 0 ? mint : accent.deep
        case .attention: Self.orange
        case .error: Color(white: 0.4)
        case .sleeping: mint.opacity(0.4)
        case .happy: Int(t * 6) % 2 == 0 ? Self.gold : mint
        default: mint
        }
    }

    // MARK: Rosto

    private func drawFace(_ pen: PixelPen) {
        let ink = Self.ink
        let cheek = mint.opacity(isError ? 0.25 : 0.75)
        pen.fill([(6, 13), (7, 13), (14, 13), (15, 13)], cheek)

        let eyes: [Cell]
        if poked || mood == .compacting {
            eyes = [(7, 10), (8, 11), (7, 12), (14, 10), (13, 11), (14, 12)]       // > <
        } else {
            switch mood {
            case .sleeping:
                eyes = [(7, 12), (8, 12), (13, 12), (14, 12)]
            case .happy:
                eyes = [(6, 12), (7, 11), (8, 11), (9, 12), (12, 12), (13, 11), (14, 11), (15, 12)]  // ^ ^
            case .error:
                eyes = [(6, 10), (8, 10), (7, 11), (6, 12), (8, 12),
                        (13, 10), (15, 10), (14, 11), (13, 12), (15, 12)]          // x x
            case .attention:
                eyes = square(6, 10, 3) + square(13, 10, 3)
            case .thinking:
                eyes = square(8, 10, 2) + square(14, 10, 2)                        // olhando pra cima
            case .typing:
                eyes = square(7, 12, 2) + square(13, 12, 2)                        // olhando as teclas
            default:
                let blink = fmod(t, 4.2) > 4.05
                let lx = Int((look.dx * 1.4).rounded()), ly = Int((look.dy * 1.4).rounded())
                eyes = blink
                    ? [(7, 12), (8, 12), (13, 12), (14, 12)]
                    : (square(7, 11, 2) + square(13, 11, 2)).map { ($0.x + lx, $0.y + ly) }
            }
        }
        pen.fill(eyes, ink)
        if mood == .attention, !poked { pen.fill([(8, 10), (15, 10)], .white) }

        switch mood {
        case .happy: pen.fill([(9, 14), (10, 14), (11, 14), (12, 14), (10, 15), (11, 15)], ink)
        case .attention: pen.fill(square(10, 14, 2), ink)
        case .error: pen.fill([(10, 14), (11, 14), (9, 15), (12, 15)], ink)
        case .sleeping: pen.fill([(10, 15), (11, 15)], ink.opacity(0.7))
        case .typing, .compacting: pen.fill([(9, 14), (10, 14), (11, 14), (12, 14)], ink)
        default: pen.fill([(9, 14), (12, 14), (10, 15), (11, 15)], ink)
        }
    }

    // MARK: Efeitos ao redor

    private func drawGround(_ pen: PixelPen) {
        guard mood != .typing else { return }
        let narrow = mood == .happy && jumpHeight >= 2
        let cells = ((narrow ? 8 : 7)...(narrow ? 13 : 14)).map { ($0, 19) }
        pen.fill(cells, mint.opacity(isError ? 0.15 : 0.35))
    }

    private func drawBehind(_ pen: PixelPen) {
        if case .juggling(let count) = mood { drawSatellites(pen, count: count, front: false) }
    }

    private func drawFront(_ pen: PixelPen) {
        switch mood {
        case .thinking: drawThoughtDots(pen)
        case .typing: drawKeys(pen)
        case .juggling(let count): drawSatellites(pen, count: count, front: true)
        case .attention: drawExclamation(pen)
        case .error: drawStorm(pen)
        case .happy: drawSparkles(pen)
        case .sleeping: drawZs(pen)
        case .compacting: drawCompactArrows(pen)
        case .idle: break
        }
    }

    private func drawThoughtDots(_ pen: PixelPen) {
        let dots: [(x: Int, y: Int, size: Int)] = [(16, 7, 1), (17, 4, 2), (19, 1, 3)]
        for (i, dot) in dots.enumerated() {
            let phase = (sin(t * 4 - Double(i) * 0.9) + 1) / 2
            let lift = phase > 0.6 ? 1 : 0
            let level = phase > 0.66 ? 1.0 : phase > 0.33 ? 0.65 : 0.35
            pen.fill(square(dot.x, dot.y - lift, dot.size), mint.opacity(level))
        }
    }

    private func drawKeys(_ pen: PixelPen) {
        for i in 0..<4 {
            let pressed = Int(t * 9 + Double(i) * 1.7) % 4 == 0
            let x = 4 + i * 4
            let cells: [Cell] = pressed ? [(x, 21), (x + 1, 21)] : square(x, 20, 2)
            pen.fill(cells, mint.opacity(pressed ? 1 : 0.45))
        }
    }

    private func drawSatellites(_ pen: PixelPen, count: Int, front: Bool) {
        let shown = min(max(count, 1), 3)
        for i in 0..<shown {
            let angle = t * 2.4 + Double(i) * (2 * .pi / Double(shown))
            let depth = sin(angle)
            guard (depth >= 0) == front else { continue }
            let x = Int((10.5 + cos(angle) * 9.5 - 1).rounded())
            let y = Int((9 + depth * 2.5).rounded())
            // Um Bittie em miniatura: antena, corpo e pés.
            let mini: [Cell] = [(x + 1, y), (x, y + 1), (x + 1, y + 1), (x + 2, y + 1), (x, y + 2), (x + 2, y + 2)]
            pen.fill(mini, mint.opacity(front ? 1 : 0.5))
        }
        if count > 3, front { drawNumber(pen, count, rightEdge: 21, top: 0) }
    }

    private func drawExclamation(_ pen: PixelPen) {
        let hop = abs(sin(t * 6)) > 0.5 ? 0 : 1
        pen.fill([(9, hop), (10, hop), (9, 1 + hop), (10, 1 + hop), (9, 2 + hop), (10, 2 + hop),
                  (9, 4 + hop), (10, 4 + hop)], Self.orange)
    }

    /// Uma nuvenzinha de chuva em cima da cabeça.
    private func drawStorm(_ pen: PixelPen) {
        var cloud: [Cell] = [(7, 0), (8, 0), (9, 0)]
        for y in 1...2 { for x in 5...11 { cloud.append((x, y)) } }
        pen.fill(cloud, Self.storm)
        for i in 0..<3 {
            let fall = fmod(t * 1.3 + Double(i) * 0.33, 1)
            let y = 3 + Int(fall * 5)
            pen.fill([(6 + i * 2, y)], Self.rainBlue.opacity(fall > 0.6 ? 0.5 : 1))
        }
    }

    private func drawSparkles(_ pen: PixelPen) {
        for i in 0..<4 {
            let angle = t * 1.2 + Double(i) * .pi / 2
            let pulse = (sin(t * 5 + Double(i)) + 1) / 2
            let x = Int((10.5 + cos(angle) * 9.5).rounded())
            let y = Int((9 + sin(angle) * 7).rounded())
            let cells: [Cell] = pulse > 0.5 ? [(x, y), (x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] : [(x, y)]
            pen.fill(cells, i % 2 == 0 ? mint : Self.gold)
        }
    }

    private func drawZs(_ pen: PixelPen) {
        // Dois "z" só, bem separados: em pixels, três se amontoam.
        for i in 0..<2 {
            let rise = fmod(t * 0.35 + Double(i) / 2, 1)
            let x = 15 + Int(rise * 4), y = 6 - Int(rise * 6)
            let big = rise > 0.5
            let glyph: [Cell] = big
                ? [(0, 0), (1, 0), (2, 0), (3, 0), (2, 1), (1, 2), (0, 3), (1, 3), (2, 3), (3, 3)]
                : [(0, 0), (1, 0), (2, 0), (1, 1), (0, 2), (1, 2), (2, 2)]
            let level = t == 0 ? 0.8 : rise > 0.66 ? 0.35 : rise > 0.33 ? 0.7 : 1
            pen.fill(glyph.map { ($0.x + x, $0.y + y) }, mint.opacity(level))
            if t == 0 { break }
        }
    }

    private func drawCompactArrows(_ pen: PixelPen) {
        let step = (sin(t * 3.2) + 1) / 2 > 0.5 ? 1 : 0
        let l = 1 + step, r = 20 - step
        pen.fill([(l, 10), (l + 1, 11), (l + 2, 12), (l + 1, 13), (l, 14)], mint)
        pen.fill([(r, 10), (r - 1, 11), (r - 2, 12), (r - 1, 13), (r, 14)], mint)
    }

    // MARK: Utilidades

    private func square(_ x: Int, _ y: Int, _ side: Int) -> [Cell] {
        (0..<side).flatMap { dy in (0..<side).map { dx in (x + dx, y + dy) } }
    }

    /// Algarismos de 3 × 5 pixels, alinhados à direita.
    private func drawNumber(_ pen: PixelPen, _ value: Int, rightEdge: Int, top: Int) {
        let digits = Array(String(min(value, 99)))
        var x = rightEdge + 1 - digits.count * 4 + 1
        for digit in digits {
            let rows = Self.font[digit] ?? []
            var cells: [Cell] = []
            for (dy, row) in rows.enumerated() {
                for (dx, bit) in row.enumerated() where bit == "#" { cells.append((x + dx, top + dy)) }
            }
            pen.fill(cells, mint)
            x += 4
        }
    }

    private static let font: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"], "1": [".#.", "##.", ".#.", ".#.", "###"],
        "2": ["###", "..#", "###", "#..", "###"], "3": ["###", "..#", ".##", "..#", "###"],
        "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", ".#.", ".#.", ".#."],
        "8": ["###", "#.#", "###", "#.#", "###"], "9": ["###", "#.#", "###", "..#", "###"],
    ]
}

/// Pinta células da grade. Células da mesma chamada viram um único caminho, sem emendas.
private struct PixelPen {
    let canvas: GraphicsContext
    let cell: CGFloat
    var dx = 0, dy = 0

    func offset(_ x: Int, _ y: Int) -> PixelPen { PixelPen(canvas: canvas, cell: cell, dx: dx + x, dy: dy + y) }

    func fill(_ cells: [(x: Int, y: Int)], _ color: Color) {
        guard !cells.isEmpty else { return }
        var path = Path()
        for c in cells {
            path.addRect(CGRect(x: CGFloat(c.x + dx) * cell, y: CGFloat(c.y + dy) * cell, width: cell, height: cell))
        }
        canvas.fill(path, with: .color(color))
    }
}
