import SwiftUI
import NimboCore

/// Zen: o quarto mascote, um gato malhado inspirado num gato de verdade. Pelo marrom rajado com o
/// "M" na testa, olhos grandes verde-amarelados, nariz rosado, focinho e queixo brancos e bigodes
/// compridos. A cor do tema vai na coleira e nos efeitos. Mesmos humores, cutucada e olhar dos
/// outros; desenhado em código num espaço de 100 × 100, sem imagens externas.
struct ZenRenderer {
    let mood: MascotMood
    let t: Double
    let poked: Bool
    let look: CGVector
    let accent: AccentTheme

    private var glow: Color { accent.color }
    private var isError: Bool { mood == .error }
    private static let orange = Color(red: 1, green: 0.66, blue: 0.3)
    private static let ink = Color(white: 0.08)

    // Pelo um tom acima do gato real para não sumir no preto da notch.
    private var fur: Color { isError ? Color(red: 0.42, green: 0.42, blue: 0.46) : Color(red: 0.56, green: 0.47, blue: 0.38) }
    private var furLight: Color { isError ? Color(red: 0.55, green: 0.55, blue: 0.6) : Color(red: 0.7, green: 0.61, blue: 0.5) }
    private var stripe: Color { isError ? Color(red: 0.26, green: 0.26, blue: 0.3) : Color(red: 0.25, green: 0.2, blue: 0.16) }
    private static let cream = Color(red: 0.96, green: 0.94, blue: 0.9)
    private static let iris = Color(red: 0.8, green: 0.84, blue: 0.5)
    private static let nose = Color(red: 0.88, green: 0.6, blue: 0.58)
    private static let innerEar = Color(red: 0.78, green: 0.58, blue: 0.55)

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let unit = min(size.width, size.height) / 100
        canvas.translateBy(x: (size.width - 100 * unit) / 2, y: (size.height - 100 * unit) / 2)
        canvas.scaleBy(x: unit, y: unit)

        drawShadow(&canvas)
        drawBehind(&canvas)

        var head = canvas
        let offset = headOffset, squash = headSquash
        head.translateBy(x: 50 + offset.width, y: 80 + offset.height)
        head.rotate(by: .degrees(headTilt))
        head.scaleBy(x: squash.width, y: squash.height)
        head.translateBy(x: -50, y: -80)
        drawEars(&head)
        drawHead(&head)
        drawEyes(&head)
        drawFace(&head)
        drawCollar(&head)

        drawFront(&canvas)
    }

    // MARK: Movimento

    private var headOffset: CGSize {
        if poked { return CGSize(width: 0, height: 2.5) }
        switch mood {
        case .idle: return CGSize(width: 0, height: sin(t * 1.8) * 1)
        case .sleeping: return CGSize(width: 0, height: 3 + sin(t * 0.9) * 0.8)
        case .thinking: return CGSize(width: 0, height: -1.5)
        case .typing: return CGSize(width: 0, height: abs(sin(t * 10)) * -0.8)
        case .juggling: return CGSize(width: sin(t * 3) * 1.2, height: 0)
        case .compacting: return .zero
        case .attention: return CGSize(width: 0, height: -abs(sin(t * 7)) * 1.5)
        case .error: return CGSize(width: 0, height: 2.5)
        case .happy: return CGSize(width: 0, height: -abs(sin(t * 4.5)) * 3)
        }
    }

    /// O gato inclina a cabeça, curioso, enquanto pensa.
    private var headTilt: Double {
        switch mood {
        case .thinking: return -7 + sin(t * 1.2) * 2
        case .idle: return sin(t * 0.7) * 1.5
        default: return 0
        }
    }

    private var headSquash: CGSize {
        if poked { return CGSize(width: 1.06, height: 0.93) }
        if mood == .compacting {
            let s = (sin(t * 3.2) + 1) / 2
            return CGSize(width: 1 - 0.08 * s, height: 1 + 0.04 * s)
        }
        return CGSize(width: 1, height: 1)
    }

    // MARK: Cabeça

    /// Orelhas: em pé no alerta, de lado no erro, um pouco caídas dormindo.
    private func drawEars(_ c: inout GraphicsContext) {
        let flatten: Double = isError ? 7 : mood == .sleeping ? 3 : 0
        let perk: Double = mood == .attention ? -3 : 0
        let twitch = mood == .idle && fmod(t, 7) < 0.25 ? 2.0 : 0
        for side in [-1.0, 1.0] {
            let tip = CGPoint(x: 50 + side * (24 + flatten), y: 15 + flatten * 0.9 + perk + (side > 0 ? twitch : 0))
            let outer = CGPoint(x: 50 + side * 31, y: 50)
            let inner = CGPoint(x: 50 + side * 9, y: 36)
            var ear = Path()
            ear.move(to: outer)
            ear.addQuadCurve(to: tip, control: CGPoint(x: 50 + side * 31, y: 28))
            ear.addQuadCurve(to: inner, control: CGPoint(x: 50 + side * 16, y: 24))
            ear.closeSubpath()
            c.fill(ear, with: .color(fur))
            var innerEar = Path()
            innerEar.move(to: CGPoint(x: 50 + side * 27, y: 44))
            innerEar.addQuadCurve(to: CGPoint(x: tip.x - side * 1.5, y: tip.y + 5), control: CGPoint(x: 50 + side * 27, y: 30))
            innerEar.addQuadCurve(to: CGPoint(x: 50 + side * 15, y: 38), control: CGPoint(x: 50 + side * 18, y: 28))
            innerEar.closeSubpath()
            c.fill(innerEar, with: .color(Self.innerEar.opacity(0.75)))
            // Tufos claros saindo da orelha, como no pelo longo.
            var tuft = Path()
            tuft.move(to: CGPoint(x: 50 + side * 22, y: 40))
            tuft.addLine(to: CGPoint(x: 50 + side * 21, y: 31))
            c.stroke(tuft, with: .color(Self.cream.opacity(0.6)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }

    private func drawHead(_ c: inout GraphicsContext) {
        // Cabeça larga com bochechas fofas.
        var head = Path()
        head.move(to: CGPoint(x: 50, y: 31))
        head.addCurve(to: CGPoint(x: 83, y: 60), control1: CGPoint(x: 72, y: 31), control2: CGPoint(x: 83, y: 44))
        head.addCurve(to: CGPoint(x: 50, y: 82), control1: CGPoint(x: 83, y: 75), control2: CGPoint(x: 68, y: 82))
        head.addCurve(to: CGPoint(x: 17, y: 60), control1: CGPoint(x: 32, y: 82), control2: CGPoint(x: 17, y: 75))
        head.addCurve(to: CGPoint(x: 50, y: 31), control1: CGPoint(x: 17, y: 44), control2: CGPoint(x: 28, y: 31))
        head.closeSubpath()
        c.fill(head, with: .linearGradient(Gradient(colors: [furLight, fur]),
                                           startPoint: CGPoint(x: 50, y: 31), endPoint: CGPoint(x: 50, y: 82)))

        // O "M" do gato malhado na testa e listras nas bochechas.
        let stripes: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 50, y: 34), CGPoint(x: 50, y: 43)),
            (CGPoint(x: 44, y: 35), CGPoint(x: 46, y: 44)),
            (CGPoint(x: 56, y: 35), CGPoint(x: 54, y: 44)),
            (CGPoint(x: 38, y: 38), CGPoint(x: 41.5, y: 45)),
            (CGPoint(x: 62, y: 38), CGPoint(x: 58.5, y: 45)),
            (CGPoint(x: 18.5, y: 59), CGPoint(x: 27, y: 61)),
            (CGPoint(x: 19.5, y: 65), CGPoint(x: 27, y: 66)),
            (CGPoint(x: 81.5, y: 59), CGPoint(x: 73, y: 61)),
            (CGPoint(x: 80.5, y: 65), CGPoint(x: 73, y: 66)),
        ]
        for (from, to) in stripes {
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            c.stroke(path, with: .color(stripe.opacity(0.85)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
        // Linha escura saindo do canto de cada olho.
        for side in [-1.0, 1.0] {
            var line = Path()
            line.move(to: CGPoint(x: 50 + side * 18, y: 56))
            line.addQuadCurve(to: CGPoint(x: 50 + side * 27, y: 54), control: CGPoint(x: 50 + side * 23, y: 57))
            c.stroke(line, with: .color(stripe.opacity(0.7)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }

        // Focinho e queixo brancos.
        c.fill(Path(ellipseIn: CGRect(x: 37, y: 61, width: 13.5, height: 11)), with: .color(Self.cream))
        c.fill(Path(ellipseIn: CGRect(x: 49.5, y: 61, width: 13.5, height: 11)), with: .color(Self.cream))
        c.fill(Path(ellipseIn: CGRect(x: 42, y: 68, width: 16, height: 11)), with: .color(Self.cream))
    }

    private func drawEyes(_ c: inout GraphicsContext) {
        let gaze = CGVector(dx: look.dx * 2, dy: look.dy * 1.6 + (mood == .thinking ? -2.2 : mood == .typing ? 1.6 : 0))
        let left = CGPoint(x: 39, y: 52), right = CGPoint(x: 61, y: 52)

        if poked {
            squint(&c, left, side: -1); squint(&c, right, side: 1)
            return
        }
        switch mood {
        case .sleeping:
            closed(&c, left); closed(&c, right)
        case .happy:
            smile(&c, left); smile(&c, right)
        case .error:
            eye(&c, left, gaze: gaze, lid: 0.5, pupil: 1.8); eye(&c, right, gaze: gaze, lid: 0.5, pupil: 1.8)
        case .attention:
            eye(&c, left, gaze: gaze, pupil: 5.5, round: true); eye(&c, right, gaze: gaze, pupil: 5.5, round: true)
        case .typing:
            eye(&c, left, gaze: gaze, lid: 0.3); eye(&c, right, gaze: gaze, lid: 0.3)
        default:
            // Piscada lenta de gato: um "eu confio em você" de vez em quando.
            let phase = fmod(t, 4.2)
            let lid = phase > 4.05 ? 1 : 0.0
            eye(&c, left, gaze: gaze, lid: lid); eye(&c, right, gaze: gaze, lid: lid)
        }
    }

    /// Olho aberto: íris verde-amarelada, pupila em fenda (ou redonda, assustada) e um brilho.
    private func eye(_ c: inout GraphicsContext, _ center: CGPoint, gaze: CGVector, lid: Double = 0,
                     pupil: CGFloat = 2.4, round: Bool = false) {
        let w: CGFloat = 13, h: CGFloat = 13.5
        let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        if lid >= 1 { closed(&c, center); return }
        var eye = c
        eye.clip(to: Path(ellipseIn: rect))
        eye.fill(Path(ellipseIn: rect), with: .color(isError ? Color(white: 0.7) : Self.iris))
        let p = CGPoint(x: center.x + gaze.dx, y: center.y + gaze.dy)
        let pupilRect = round
            ? CGRect(x: p.x - pupil / 2, y: p.y - pupil / 2, width: pupil, height: pupil)
            : CGRect(x: p.x - pupil / 2, y: p.y - 5, width: pupil, height: 10)
        eye.fill(Path(roundedRect: pupilRect, cornerRadius: pupil / 2), with: .color(Self.ink))
        eye.fill(Path(ellipseIn: CGRect(x: p.x + 1.2, y: p.y - 4, width: 2.6, height: 2.6)), with: .color(.white.opacity(0.9)))
        if lid > 0 {
            eye.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: w, height: h * lid)), with: .color(fur))
        }
        c.stroke(Path(ellipseIn: rect), with: .color(Self.ink.opacity(0.85)), lineWidth: 1.2)
    }

    private func closed(_ c: inout GraphicsContext, _ p: CGPoint) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 5.5, y: p.y))
        path.addQuadCurve(to: CGPoint(x: p.x + 5.5, y: p.y), control: CGPoint(x: p.x, y: p.y + 4))
        c.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    private func smile(_ c: inout GraphicsContext, _ p: CGPoint) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 5.5, y: p.y + 2))
        path.addQuadCurve(to: CGPoint(x: p.x + 5.5, y: p.y + 2), control: CGPoint(x: p.x, y: p.y - 5))
        c.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    /// Olhos apertados de susto ao ser cutucado: > <.
    private func squint(_ c: inout GraphicsContext, _ p: CGPoint, side: Double) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 4.5 * side, y: p.y - 4))
        path.addLine(to: CGPoint(x: p.x + 4 * side, y: p.y))
        path.addLine(to: CGPoint(x: p.x - 4.5 * side, y: p.y + 4))
        c.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    /// Nariz rosado, boca em "w" e bigodes compridos.
    private func drawFace(_ c: inout GraphicsContext) {
        var nose = Path()
        nose.move(to: CGPoint(x: 46.5, y: 61.5))
        nose.addQuadCurve(to: CGPoint(x: 53.5, y: 61.5), control: CGPoint(x: 50, y: 60))
        nose.addQuadCurve(to: CGPoint(x: 50, y: 65.5), control: CGPoint(x: 53, y: 64))
        nose.addQuadCurve(to: CGPoint(x: 46.5, y: 61.5), control: CGPoint(x: 47, y: 64))
        c.fill(nose, with: .color(Self.nose))

        var mouth = Path()
        mouth.move(to: CGPoint(x: 50, y: 65.5))
        mouth.addLine(to: CGPoint(x: 50, y: 67.5))
        let open = mood == .happy || mood == .attention
        mouth.move(to: CGPoint(x: 45.5, y: 68))
        mouth.addQuadCurve(to: CGPoint(x: 50, y: 67.5), control: CGPoint(x: 48, y: 70))
        mouth.addQuadCurve(to: CGPoint(x: 54.5, y: 68), control: CGPoint(x: 52, y: 70))
        c.stroke(mouth, with: .color(Self.ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        if open {
            c.fill(Path(ellipseIn: CGRect(x: 47.8, y: 68.6, width: 4.4, height: mood == .attention ? 4 : 3)),
                   with: .color(Color(red: 0.6, green: 0.3, blue: 0.32)))
        }

        // Bigodes: mexem um pouco ao respirar.
        let sway = sin(t * 1.8) * 0.8
        for side in [-1.0, 1.0] {
            for (i, spread) in [-4.0, 0.0, 4.5].enumerated() {
                var whisker = Path()
                let start = CGPoint(x: 50 + side * 8, y: 65 + Double(i) * 1.6)
                let end = CGPoint(x: 50 + side * 46, y: 61 + spread * 1.4 + sway)
                whisker.move(to: start)
                whisker.addQuadCurve(to: end, control: CGPoint(x: 50 + side * 28, y: 62 + spread * 0.6))
                c.stroke(whisker, with: .color(.white.opacity(0.75)), lineWidth: 0.7)
            }
        }
    }

    /// Coleira na cor do tema, com uma plaquinha.
    private func drawCollar(_ c: inout GraphicsContext) {
        var collar = Path()
        collar.move(to: CGPoint(x: 31, y: 77))
        collar.addQuadCurve(to: CGPoint(x: 69, y: 77), control: CGPoint(x: 50, y: 85))
        c.stroke(collar, with: .color(glow.opacity(isError ? 0.4 : 1)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        let swing = sin(t * 2) * (mood == .happy ? 1.5 : 0.4)
        c.fill(Path(ellipseIn: CGRect(x: 47.2 + swing, y: 81, width: 5.6, height: 5.6)),
               with: .color(Color(red: 0.95, green: 0.8, blue: 0.4)))
    }

    // MARK: Efeitos ao redor

    private func drawShadow(_ c: inout GraphicsContext) {
        let lift = mood == .happy ? abs(sin(t * 4.5)) : 0
        let w = 54 - lift * 8
        c.fill(Path(ellipseIn: CGRect(x: 50 - w / 2, y: 90, width: w, height: 4)),
               with: .color(glow.opacity(isError ? 0.12 : 0.26 - lift * 0.08)))
    }

    private func drawBehind(_ c: inout GraphicsContext) {
        if case .juggling(let count) = mood { drawYarn(&c, count: count, front: false) }
    }

    private func drawFront(_ c: inout GraphicsContext) {
        switch mood {
        case .thinking: drawThought(&c)
        case .typing: drawPaws(&c)
        case .juggling(let count): drawYarn(&c, count: count, front: true)
        case .attention: drawBadge(&c)
        case .error: drawWarning(&c)
        case .happy: drawHeart(&c)
        case .sleeping: drawZs(&c)
        case .compacting: drawChevrons(&c)
        case .idle: break
        }
    }

    /// Pensando: três bolinhas subindo, como quem olha para o alto.
    private func drawThought(_ c: inout GraphicsContext) {
        for i in 0..<3 {
            let active = Int(t * 3) % 3 == i
            let r = 1.8 + Double(i) * 0.8
            let center = CGPoint(x: 74 + Double(i) * 6, y: 22 - Double(i) * 6)
            c.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                   with: .color(glow.opacity(active ? 1 : 0.35)))
        }
    }

    /// Trabalhando: as patinhas batem no teclado.
    private func drawPaws(_ c: inout GraphicsContext) {
        for side in [-1.0, 1.0] {
            let down = (Int(t * 8) + (side > 0 ? 1 : 0)) % 2 == 0
            let rect = CGRect(x: 50 + side * 14 - 6, y: down ? 86 : 84, width: 12, height: 7)
            c.fill(Path(roundedRect: rect, cornerRadius: 3.5), with: .color(Self.cream))
            for toe in 0..<3 {
                c.fill(Path(ellipseIn: CGRect(x: rect.minX + 1.8 + Double(toe) * 3, y: rect.minY + 1, width: 2, height: 1.6)),
                       with: .color(Self.nose.opacity(0.6)))
            }
        }
        for i in 0..<4 {
            let pressed = Int(t * 9 + Double(i) * 1.7) % 4 == 0
            c.fill(Path(roundedRect: CGRect(x: 29 + Double(i) * 11, y: 95, width: 9, height: pressed ? 1.4 : 2.2), cornerRadius: 1),
                   with: .color(glow.opacity(pressed ? 1 : 0.4)))
        }
    }

    /// Subagentes: novelos de lã girando em volta.
    private func drawYarn(_ c: inout GraphicsContext, count: Int, front: Bool) {
        let shown = min(max(count, 1), 3)
        for i in 0..<shown {
            let angle = t * 2.4 + Double(i) * (2 * .pi / Double(shown))
            let depth = sin(angle)
            guard (depth >= 0) == front else { continue }
            let center = CGPoint(x: 50 + cos(angle) * 45, y: 52 + depth * 8 - 4)
            let r = 4.2 * (0.8 + 0.25 * depth)
            let ball = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            c.fill(Path(ellipseIn: ball), with: .color(glow.opacity(front ? 1 : 0.55)))
            var thread = Path()
            thread.move(to: CGPoint(x: center.x - r * 0.7, y: center.y - r * 0.3))
            thread.addQuadCurve(to: CGPoint(x: center.x + r * 0.7, y: center.y + r * 0.3), control: CGPoint(x: center.x, y: center.y - r))
            c.stroke(thread, with: .color(Self.ink.opacity(0.35)), lineWidth: 0.8)
        }
        if count > 3, front {
            c.draw(Text("\(count)").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(glow),
                   at: CGPoint(x: 89, y: 13))
        }
    }

    private func drawBadge(_ c: inout GraphicsContext) {
        let pulse = (sin(t * 6) + 1) / 2
        let center = CGPoint(x: 84, y: 16)
        c.fill(Path(ellipseIn: CGRect(x: center.x - 9 - pulse * 2, y: center.y - 9 - pulse * 2,
                                      width: 18 + pulse * 4, height: 18 + pulse * 4)),
               with: .color(Self.orange.opacity(0.18)))
        c.fill(Path(ellipseIn: CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)), with: .color(Self.orange))
        c.fill(Path(roundedRect: CGRect(x: center.x - 1.2, y: center.y - 4.5, width: 2.4, height: 5.6), cornerRadius: 1.2),
               with: .color(Self.ink))
        c.fill(Path(ellipseIn: CGRect(x: center.x - 1.3, y: center.y + 2.2, width: 2.6, height: 2.6)), with: .color(Self.ink))
    }

    private func drawWarning(_ c: inout GraphicsContext) {
        let level = 0.55 + 0.45 * (sin(t * 1.3 * 2 * .pi) + 1) / 2
        let tint = Color(red: 0.62, green: 0.68, blue: 0.82).opacity(level)
        var triangle = Path()
        triangle.move(to: CGPoint(x: 84, y: 6))
        triangle.addLine(to: CGPoint(x: 93, y: 21))
        triangle.addLine(to: CGPoint(x: 75, y: 21))
        triangle.closeSubpath()
        c.stroke(triangle, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        c.fill(Path(roundedRect: CGRect(x: 83.1, y: 11, width: 1.8, height: 5), cornerRadius: 0.9), with: .color(tint))
        c.fill(Path(ellipseIn: CGRect(x: 83, y: 17, width: 2, height: 2)), with: .color(tint))
    }

    /// Concluído: um coraçãozinho que pulsa.
    private func drawHeart(_ c: inout GraphicsContext) {
        let pulse = 1 + (sin(t * 4) + 1) / 2 * 0.15
        var heart = Path()
        heart.move(to: CGPoint(x: 0, y: 3.5))
        heart.addCurve(to: CGPoint(x: -5, y: -2), control1: CGPoint(x: -3, y: 1), control2: CGPoint(x: -5.5, y: 0.5))
        heart.addCurve(to: CGPoint(x: 0, y: -2.5), control1: CGPoint(x: -4.5, y: -5.5), control2: CGPoint(x: -1, y: -5))
        heart.addCurve(to: CGPoint(x: 5, y: -2), control1: CGPoint(x: 1, y: -5), control2: CGPoint(x: 4.5, y: -5.5))
        heart.addCurve(to: CGPoint(x: 0, y: 3.5), control1: CGPoint(x: 5.5, y: 0.5), control2: CGPoint(x: 3, y: 1))
        var layer = c
        layer.translateBy(x: 84, y: 17)
        layer.scaleBy(x: 1.5 * pulse, y: 1.5 * pulse)
        layer.fill(heart, with: .color(glow))
    }

    private func drawZs(_ c: inout GraphicsContext) {
        for i in 0..<2 {
            let rise = fmod(t * 0.35 + Double(i) / 2, 1)
            let point = CGPoint(x: 80 + rise * 10, y: 24 - rise * 18)
            c.draw(Text("z").font(.system(size: 9 + rise * 5, weight: .semibold, design: .rounded))
                    .foregroundStyle(glow.opacity(t == 0 ? 0.7 : 0.9 - rise * 0.8)),
                   at: point)
            if t == 0 { break }
        }
    }

    private func drawChevrons(_ c: inout GraphicsContext) {
        let s = (sin(t * 3.2) + 1) / 2 * 2.5
        for (x, d) in [(4.0 + s, 1.0), (96.0 - s, -1.0)] {
            var chevron = Path()
            chevron.move(to: CGPoint(x: x, y: 50))
            chevron.addLine(to: CGPoint(x: x + 4 * d, y: 55))
            chevron.addLine(to: CGPoint(x: x, y: 60))
            c.stroke(chevron, with: .color(glow), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
    }
}
