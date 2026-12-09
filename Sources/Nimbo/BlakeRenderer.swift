import SwiftUI
import NimboCore

/// Blake: o terceiro mascote, um robô sóbrio. Cabeça lisa com visor escuro e dois olhos em
/// barra que brilham na cor do tema; sem bochechas nem boca. Expressões contidas (sério, não
/// bravo), movimentos menores e efeitos discretos. Mesmos humores, cutucada, olhar e temas
/// do Nimbo. Desenhado em código num espaço de 100 × 100, sem imagens externas.
struct BlakeRenderer {
    let mood: MascotMood
    let t: Double
    let poked: Bool
    let look: CGVector
    let accent: AccentTheme

    private var glow: Color { accent.color }
    private var isError: Bool { mood == .error }
    private static let orange = Color(red: 1, green: 0.66, blue: 0.3)
    private static let visor = Color(white: 0.09)

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let unit = min(size.width, size.height) / 100
        canvas.translateBy(x: (size.width - 100 * unit) / 2, y: (size.height - 100 * unit) / 2)
        canvas.scaleBy(x: unit, y: unit)

        drawShadow(&canvas)
        drawBehind(&canvas)

        var head = canvas
        let offset = headOffset, squash = headSquash
        head.translateBy(x: 50 + offset.width, y: 78 + offset.height)
        head.scaleBy(x: squash.width, y: squash.height)
        head.translateBy(x: -50, y: -78)
        drawHead(&head)
        drawEyes(&head)

        drawFront(&canvas)
    }

    // MARK: Movimento (contido)

    private var headOffset: CGSize {
        if poked { return CGSize(width: 0, height: 2) }
        switch mood {
        case .idle: return CGSize(width: 0, height: sin(t * 2) * 1)
        case .sleeping: return CGSize(width: 0, height: 2.5 + sin(t * 0.9) * 0.8)
        case .thinking: return CGSize(width: 0, height: sin(t * 1.6) * 0.8)
        case .typing: return CGSize(width: 0, height: abs(sin(t * 12)) * -0.8)
        case .juggling: return CGSize(width: sin(t * 3) * 0.8, height: 0)
        case .compacting: return .zero
        case .attention: return CGSize(width: sin(t * 28) * (fmod(t, 1.6) < 0.35 ? 1 : 0), height: 0)
        case .error: return CGSize(width: 0, height: 2)
        case .happy: return CGSize(width: 0, height: -abs(sin(t * 4.5)) * 3)
        }
    }

    private var headSquash: CGSize {
        if poked { return CGSize(width: 1.06, height: 0.93) }
        switch mood {
        case .compacting:
            let s = (sin(t * 3.2) + 1) / 2
            return CGSize(width: 1 - 0.08 * s, height: 1 + 0.04 * s)
        default: return CGSize(width: 1, height: 1)
        }
    }

    // MARK: Cabeça

    private func drawHead(_ c: inout GraphicsContext) {
        let top = isError ? Color(red: 0.66, green: 0.7, blue: 0.78) : Color(white: 0.93)
        let bottom = isError ? Color(red: 0.52, green: 0.56, blue: 0.64) : Color(white: 0.76)
        let pod = isError ? Color(red: 0.42, green: 0.45, blue: 0.52) : Color(white: 0.55)

        // Módulos laterais com uma luz fina na cor do tema.
        for x in [12.0, 82.0] {
            c.fill(Path(roundedRect: CGRect(x: x, y: 44, width: 6, height: 18), cornerRadius: 2.5), with: .color(pod))
            c.fill(Path(roundedRect: CGRect(x: x + 2, y: 49, width: 2, height: 8), cornerRadius: 1),
                   with: .color(glow.opacity(isError ? 0.2 : mood == .sleeping ? 0.35 : 0.8)))
        }

        let shell = Path(roundedRect: CGRect(x: 18, y: 26, width: 64, height: 52), cornerRadius: 19)
        c.fill(shell, with: .linearGradient(Gradient(colors: [top, bottom]),
                                            startPoint: CGPoint(x: 50, y: 26), endPoint: CGPoint(x: 50, y: 78)))
        // Sensor no alto da cabeça e um filete de brilho.
        c.fill(Path(roundedRect: CGRect(x: 44, y: 30, width: 12, height: 2.4), cornerRadius: 1.2),
               with: .color(Color(white: 0.5).opacity(0.5)))
        // Visor.
        c.fill(Path(roundedRect: CGRect(x: 26, y: 38, width: 48, height: 26), cornerRadius: 11), with: .color(Self.visor))
    }

    private func drawEyes(_ c: inout GraphicsContext) {
        let left = CGPoint(x: 40 + look.dx * 3.5, y: 51 + look.dy * 2.5)
        let right = CGPoint(x: 60 + look.dx * 3.5, y: 51 + look.dy * 2.5)

        if poked {
            bar(&c, left, width: 11, height: 1.8); bar(&c, right, width: 11, height: 1.8)
            return
        }
        switch mood {
        case .sleeping:
            bar(&c, left.offset(0, 4), width: 10, height: 1.6, opacity: 0.45)
            bar(&c, right.offset(0, 4), width: 10, height: 1.6, opacity: 0.45)
        case .happy:
            arc(&c, left); arc(&c, right)
        case .error:
            bar(&c, left.offset(0, 2), width: 8, height: 2.2, color: Color(white: 0.55))
            bar(&c, right.offset(0, 2), width: 8, height: 2.2, color: Color(white: 0.55))
        case .attention:
            bar(&c, left, width: 9, height: 9); bar(&c, right, width: 9, height: 9)
        case .thinking:
            bar(&c, left.offset(3, -3), width: 10, height: 5); bar(&c, right.offset(3, -3), width: 10, height: 5)
        case .typing:
            bar(&c, left.offset(0, 2.5), width: 12, height: 3.2); bar(&c, right.offset(0, 2.5), width: 12, height: 3.2)
            drawScanline(&c)
        case .compacting:
            bar(&c, left, width: 10, height: 2.4); bar(&c, right, width: 10, height: 2.4)
        default:
            let blink = fmod(t, 4.2) > 4.05
            bar(&c, left, width: 12, height: blink ? 1.6 : 6)
            bar(&c, right, width: 12, height: blink ? 1.6 : 6)
        }
    }

    /// Olho em barra com um brilho suave em volta.
    private func bar(_ c: inout GraphicsContext, _ p: CGPoint, width w: CGFloat, height h: CGFloat,
                     opacity: Double = 1, color: Color? = nil) {
        let tint = color ?? glow
        let rect = CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
        if color == nil {
            c.fill(Path(roundedRect: rect.insetBy(dx: -2.2, dy: -2.2), cornerRadius: (h + 4.4) / 2),
                   with: .color(tint.opacity(0.22 * opacity)))
        }
        c.fill(Path(roundedRect: rect, cornerRadius: min(w, h) / 2), with: .color(tint.opacity(opacity)))
    }

    /// Olho satisfeito: um arco discreto, não um sorriso de desenho.
    private func arc(_ c: inout GraphicsContext, _ p: CGPoint) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 5.5, y: p.y + 2))
        path.addQuadCurve(to: CGPoint(x: p.x + 5.5, y: p.y + 2), control: CGPoint(x: p.x, y: p.y - 4))
        c.stroke(path, with: .color(glow.opacity(0.25)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        c.stroke(path, with: .color(glow), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
    }

    /// Uma linha que varre o visor enquanto trabalha.
    private func drawScanline(_ c: inout GraphicsContext) {
        let x = 30 + (sin(t * 3) + 1) / 2 * 40
        c.fill(Path(CGRect(x: x - 0.6, y: 41, width: 1.2, height: 20)), with: .color(glow.opacity(0.25)))
    }

    // MARK: Efeitos ao redor

    private func drawShadow(_ c: inout GraphicsContext) {
        let lift = mood == .happy ? abs(sin(t * 4.5)) : 0
        let w = 52 - lift * 8
        c.fill(Path(ellipseIn: CGRect(x: 50 - w / 2, y: 83, width: w, height: 4)),
               with: .color(glow.opacity(isError ? 0.12 : 0.28 - lift * 0.08)))
    }

    private func drawBehind(_ c: inout GraphicsContext) {
        if case .juggling(let count) = mood { drawDrones(&c, count: count, front: false) }
    }

    private func drawFront(_ c: inout GraphicsContext) {
        switch mood {
        case .thinking: drawSpinner(&c)
        case .typing: drawKeys(&c)
        case .juggling(let count): drawDrones(&c, count: count, front: true)
        case .attention: drawBadge(&c)
        case .error: drawWarning(&c)
        case .happy: drawCheck(&c)
        case .sleeping: drawZs(&c)
        case .compacting: drawChevrons(&c)
        case .idle: break
        }
    }

    private func drawSpinner(_ c: inout GraphicsContext) {
        let center = CGPoint(x: 84, y: 15), r = 7.0
        c.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                 with: .color(glow.opacity(0.2)), lineWidth: 2.2)
        var arc = Path()
        let start = Angle(radians: t * 3.2)
        arc.addArc(center: center, radius: r, startAngle: start, endAngle: start + .degrees(100), clockwise: false)
        c.stroke(arc, with: .color(glow), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    }

    private func drawKeys(_ c: inout GraphicsContext) {
        for i in 0..<4 {
            let pressed = Int(t * 9 + Double(i) * 1.7) % 4 == 0
            let rect = CGRect(x: 29 + Double(i) * 11, y: pressed ? 91 : 90, width: 9, height: pressed ? 1.6 : 2.6)
            c.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(glow.opacity(pressed ? 1 : 0.4)))
        }
    }

    /// Subagentes: pequenos drones quadrados em órbita.
    private func drawDrones(_ c: inout GraphicsContext, count: Int, front: Bool) {
        let shown = min(max(count, 1), 3)
        for i in 0..<shown {
            let angle = t * 2.4 + Double(i) * (2 * .pi / Double(shown))
            let depth = sin(angle)
            guard (depth >= 0) == front else { continue }
            let center = CGPoint(x: 50 + cos(angle) * 45, y: 50 + depth * 8 - 4)
            let s = 7 * (0.8 + 0.25 * depth)
            let rect = CGRect(x: center.x - s / 2, y: center.y - s / 2, width: s, height: s)
            c.fill(Path(roundedRect: rect, cornerRadius: s * 0.25), with: .color(Color(white: front ? 0.85 : 0.55)))
            c.fill(Path(roundedRect: CGRect(x: center.x - s * 0.3, y: center.y - s * 0.08, width: s * 0.6, height: s * 0.16),
                        cornerRadius: s * 0.08), with: .color(glow.opacity(front ? 1 : 0.5)))
        }
        if count > 3, front {
            c.draw(Text("\(count)").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(glow),
                   at: CGPoint(x: 89, y: 13))
        }
    }

    private func drawBadge(_ c: inout GraphicsContext) {
        let pulse = (sin(t * 6) + 1) / 2
        let center = CGPoint(x: 50, y: 13)
        c.fill(Path(ellipseIn: CGRect(x: center.x - 10 - pulse * 2, y: center.y - 10 - pulse * 2,
                                      width: 20 + pulse * 4, height: 20 + pulse * 4)),
               with: .color(Self.orange.opacity(0.18)))
        c.fill(Path(ellipseIn: CGRect(x: center.x - 7.5, y: center.y - 7.5, width: 15, height: 15)), with: .color(Self.orange))
        c.fill(Path(roundedRect: CGRect(x: center.x - 1.2, y: center.y - 4.8, width: 2.4, height: 6), cornerRadius: 1.2),
               with: .color(Self.visor))
        c.fill(Path(ellipseIn: CGRect(x: center.x - 1.3, y: center.y + 2.4, width: 2.6, height: 2.6)), with: .color(Self.visor))
    }

    /// Erro: um triângulo de aviso que acende e apaga devagar, sem drama.
    private func drawWarning(_ c: inout GraphicsContext) {
        let level = 0.55 + 0.45 * (sin(t * 1.3 * 2 * .pi) + 1) / 2
        let tint = Color(red: 0.62, green: 0.68, blue: 0.82).opacity(level)
        var triangle = Path()
        triangle.move(to: CGPoint(x: 50, y: 4))
        triangle.addLine(to: CGPoint(x: 59, y: 19))
        triangle.addLine(to: CGPoint(x: 41, y: 19))
        triangle.closeSubpath()
        c.stroke(triangle, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        c.fill(Path(roundedRect: CGRect(x: 49.1, y: 9, width: 1.8, height: 5), cornerRadius: 0.9), with: .color(tint))
        c.fill(Path(ellipseIn: CGRect(x: 49, y: 15, width: 2, height: 2)), with: .color(tint))
    }

    /// Concluído: um selo de visto que aparece e pulsa de leve.
    private func drawCheck(_ c: inout GraphicsContext) {
        let pulse = (sin(t * 2.4) + 1) / 2
        let center = CGPoint(x: 83, y: 17), r = 8 + pulse * 1
        c.fill(Path(ellipseIn: CGRect(x: center.x - r - 3, y: center.y - r - 3, width: (r + 3) * 2, height: (r + 3) * 2)),
               with: .color(glow.opacity(0.15 * (1 - pulse))))
        c.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(glow))
        var check = Path()
        check.move(to: CGPoint(x: center.x - 3.6, y: center.y + 0.2))
        check.addLine(to: CGPoint(x: center.x - 1, y: center.y + 2.8))
        check.addLine(to: CGPoint(x: center.x + 3.8, y: center.y - 2.6))
        c.stroke(check, with: .color(Self.visor), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func drawZs(_ c: inout GraphicsContext) {
        for i in 0..<2 {
            let rise = fmod(t * 0.35 + Double(i) / 2, 1)
            let point = CGPoint(x: 80 + rise * 10, y: 26 - rise * 20)
            c.draw(Text("z").font(.system(size: 9 + rise * 5, weight: .medium, design: .monospaced))
                    .foregroundStyle(glow.opacity(t == 0 ? 0.7 : 0.9 - rise * 0.8)),
                   at: point)
            if t == 0 { break }
        }
    }

    private func drawChevrons(_ c: inout GraphicsContext) {
        let s = (sin(t * 3.2) + 1) / 2 * 2.5
        for (x, d) in [(4.0 + s, 1.0), (96.0 - s, -1.0)] {
            var chevron = Path()
            chevron.move(to: CGPoint(x: x, y: 47))
            chevron.addLine(to: CGPoint(x: x + 4 * d, y: 52))
            chevron.addLine(to: CGPoint(x: x, y: 57))
            c.stroke(chevron, with: .color(glow), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
    }
}

private extension CGPoint {
    func offset(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: x + dx, y: y + dy) }
}
