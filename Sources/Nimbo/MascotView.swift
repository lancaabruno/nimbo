import AppKit
import SwiftUI
import NimboCore

/// O mascote do Nimbo (a nuvem, o Bittie de 8 bits, o Blake, o Zen ou o orbe Echo) que reage aos agentes.
/// Desenho e animações originais, feitos em código, sem imagens externas.
struct MascotView: View {
    var mood: MascotMood
    var size: CGFloat
    /// Anima continuamente. Desligado, desenha um quadro parado (sem custo em repouso).
    var animated: Bool
    var poked = false
    var tracksPointer = false
    /// Quadros por segundo enquanto anima (menos em repouso, para gastar menos energia).
    var frameRate: Double = 30
    var pet: MascotCharacter = ThemeStore.shared.pet
    var accent: AccentTheme = ThemeStore.shared.accent

    /// Echo: trocas de humor recentes (para misturar uma na outra) e a última cutucada.
    @State private var echoChanges: [(mood: MascotMood, at: Double)] = []
    @State private var echoPokedAt: Double?

    var body: some View {
        Group {
            if !animated {
                frame(t: 0)
            } else if frameRate >= 30 {
                TimelineView(.animation(minimumInterval: 1.0 / frameRate)) { frame(t: $0.date.timeIntervalSinceReferenceDate) }
            } else if mood == .idle, pet != .echo {
                // Em repouso só a piscada muda de forma visível: desenha apenas os quadros dela.
                TimelineView(BlinkSchedule()) { frame(t: $0.date.timeIntervalSinceReferenceDate) }
            } else {
                // Ritmo baixo: um timer periódico, sem manter o display link a 60 Hz.
                TimelineView(.periodic(from: .now, by: 1.0 / frameRate)) { frame(t: $0.date.timeIntervalSinceReferenceDate) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Self.accessibilityLabel(mood))
        .onChange(of: mood) { old, new in
            guard pet == .echo else { return }
            let now = Date.now.timeIntervalSinceReferenceDate
            var changes = echoChanges.last?.mood == old ? echoChanges : [(old, now - EchoRenderer.blendDuration)]
            // O que já assentou por completo cobre tudo o que veio antes.
            if let settled = changes.lastIndex(where: { now - $0.at >= EchoRenderer.blendDuration }) {
                changes = Array(changes[settled...])
            }
            echoChanges = changes + [(new, now)]
        }
        .onChange(of: poked) { _, poked in
            if poked, pet == .echo { echoPokedAt = Date.now.timeIntervalSinceReferenceDate }
        }
    }

    /// Mistura de humores do Echo agora. Parado (sem animação), só o humor atual.
    private func echoMoods(at t: Double) -> [(mood: MascotMood, weight: Double)] {
        guard animated, echoChanges.last?.mood == mood else { return [(mood, 1)] }
        return EchoRenderer.weights(echoChanges, now: t)
    }

    private func frame(t: Double) -> some View {
        Canvas { canvas, canvasSize in
            let look = tracksPointer && mood == .idle ? Self.pointerLook() : .zero
            if pet == .echo {
                // O Echo não salta: mistura o humor que sai com o que entra e amortece a cutucada.
                EchoRenderer(moods: echoMoods(at: t), t: t,
                             pokeAge: animated ? echoPokedAt.map { t - $0 } : (poked ? 0.18 : nil),
                             look: look, accent: accent)
                    .draw(in: &canvas, size: canvasSize)
            } else {
                PetRenderer(pet: pet, mood: mood, t: t, poked: poked, look: look, accent: accent)
                    .draw(in: &canvas, size: canvasSize)
            }
        }
        .drawingGroup()
    }

    /// Direção do cursor em relação ao topo central da tela da notch (onde o mascote fica).
    @MainActor private static func pointerLook() -> CGVector {
        guard let frame = NimboDisplay.target?.frame else { return .zero }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - frame.midX
        let dy = (frame.maxY - 140) - mouse.y
        let length = max(1, hypot(dx, dy))
        let strength = min(1, length / 300)
        return CGVector(dx: dx / length * strength, dy: dy / length * strength)
    }

    static func accessibilityLabel(_ mood: MascotMood) -> String {
        switch mood {
        case .idle: L10n.t("Mascote aguardando", "Mascot waiting")
        case .thinking: L10n.t("Mascote pensando", "Mascot thinking")
        case .typing: L10n.t("Mascote trabalhando", "Mascot working")
        case .juggling(let count): L10n.t("Mascote com \(count) subagentes", "Mascot with \(count) subagents")
        case .compacting: L10n.t("Mascote compactando", "Mascot compacting")
        case .attention: L10n.t("Mascote pedindo atenção", "Mascot asking for attention")
        case .error: L10n.t("Mascote com erro", "Mascot with an error")
        case .happy: L10n.t("Mascote comemorando", "Mascot celebrating")
        case .sleeping: L10n.t("Mascote dormindo", "Mascot sleeping")
        }
    }
}

/// Agenda só o início e o fim de cada piscada (o desenho pisca quando `t mod 4,2 > 4,05`).
private struct BlinkSchedule: TimelineSchedule {
    static let period = 4.2
    static let closesAt = 4.05

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var reference = startDate.timeIntervalSinceReferenceDate
        var first = true
        return AnyIterator {
            if first { first = false; return startDate }
            let cycle = (reference / Self.period).rounded(.down) * Self.period
            let candidates = [cycle + Self.closesAt + 0.01, cycle + Self.period + 0.01, cycle + Self.period + Self.closesAt + 0.01]
            guard let next = candidates.first(where: { $0 > reference + 0.001 }) else { return nil }
            reference = next
            return Date(timeIntervalSinceReferenceDate: next)
        }
    }
}

/// Desenha um quadro do mascote escolhido, na cor do tema.
struct PetRenderer {
    let pet: MascotCharacter
    let mood: MascotMood
    let t: Double
    let poked: Bool
    var look: CGVector = .zero
    let accent: AccentTheme

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        switch pet {
        case .nimbo: MascotRenderer(mood: mood, t: t, poked: poked, look: look, accent: accent).draw(in: &canvas, size: size)
        case .bittie: BittieRenderer(mood: mood, t: t, poked: poked, look: look, accent: accent).draw(in: &canvas, size: size)
        case .blake: BlakeRenderer(mood: mood, t: t, poked: poked, look: look, accent: accent).draw(in: &canvas, size: size)
        case .zen: ZenRenderer(mood: mood, t: t, poked: poked, look: look, accent: accent).draw(in: &canvas, size: size)
        case .echo: EchoRenderer(mood: mood, t: t, poked: poked, look: look, accent: accent).draw(in: &canvas, size: size)
        }
    }
}

/// Desenha um quadro do Nimbo num espaço de 100 × 100.
private struct MascotRenderer {
    let mood: MascotMood
    let t: Double
    let poked: Bool
    let look: CGVector
    let accent: AccentTheme

    private var mint: Color { accent.color }

    private var bodyColor: Color {
        mood == .error ? Color(red: 0.62, green: 0.66, blue: 0.74) : Color(white: 0.97)
    }

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let unit = min(size.width, size.height) / 100
        canvas.translateBy(x: (size.width - 100 * unit) / 2, y: (size.height - 100 * unit) / 2)
        canvas.scaleBy(x: unit, y: unit)

        drawBehind(&canvas)

        var body = canvas
        let offset = bodyOffset
        let squash = bodySquash
        body.translateBy(x: 50 + offset.width, y: 62 + offset.height)
        body.scaleBy(x: squash.width, y: squash.height)
        body.translateBy(x: -50, y: -62)
        drawCloud(&body)
        drawFace(&body)

        drawFront(&canvas)
    }

    // MARK: Movimento do corpo

    private var bodyOffset: CGSize {
        if poked { return CGSize(width: 0, height: 3) }
        switch mood {
        case .idle: return CGSize(width: 0, height: sin(t * 2) * 1.6)
        case .sleeping: return CGSize(width: 0, height: sin(t * 0.9) * 1.4 + 2)
        case .thinking: return CGSize(width: 0, height: sin(t * 1.6) * 1.2)
        case .typing: return CGSize(width: 0, height: abs(sin(t * 12)) * -1.6)
        case .juggling: return CGSize(width: sin(t * 3) * 1.5, height: sin(t * 6) * 1)
        case .compacting: return .zero
        case .attention: return CGSize(width: sin(t * 28) * (fmod(t, 1.6) < 0.45 ? 1.6 : 0), height: 0)
        case .error: return CGSize(width: 0, height: 2)
        case .happy: return CGSize(width: 0, height: -abs(sin(t * 4.5)) * 7)
        }
    }

    private var bodySquash: CGSize {
        if poked { return CGSize(width: 1.12, height: 0.86) }
        switch mood {
        case .compacting:
            let s = (sin(t * 3.2) + 1) / 2
            return CGSize(width: 1 - 0.12 * s, height: 1 + 0.06 * s)
        case .happy:
            let landing = max(0, 1 - abs(sin(t * 4.5)) * 6)
            return CGSize(width: 1 + 0.05 * landing, height: 1 - 0.05 * landing)
        case .sleeping:
            let breath = (sin(t * 0.9) + 1) / 2
            return CGSize(width: 1 + 0.02 * breath, height: 1 - 0.02 * breath)
        default: return CGSize(width: 1, height: 1)
        }
    }

    // MARK: Corpo e rosto

    private func drawCloud(_ c: inout GraphicsContext) {
        var shape = Path()
        shape.addEllipse(in: CGRect(x: 12, y: 40, width: 40, height: 40))
        shape.addEllipse(in: CGRect(x: 26, y: 22, width: 50, height: 50))
        shape.addEllipse(in: CGRect(x: 52, y: 38, width: 38, height: 38))
        shape.addRoundedRect(in: CGRect(x: 12, y: 52, width: 78, height: 30), cornerSize: CGSize(width: 15, height: 15))
        c.fill(shape, with: .color(bodyColor))
        // Sombra suave na base, no tom menta do Nimbo.
        var base = Path()
        base.addRoundedRect(in: CGRect(x: 18, y: 76, width: 66, height: 6), cornerSize: CGSize(width: 3, height: 3))
        c.fill(base, with: .color(mint.opacity(mood == .error ? 0.15 : 0.35)))
    }

    private func drawFace(_ c: inout GraphicsContext) {
        let left = CGPoint(x: 40 + look.dx * 3, y: 57 + look.dy * 2.5)
        let right = CGPoint(x: 62 + look.dx * 3, y: 57 + look.dy * 2.5)
        let ink = Color(white: 0.08)

        // Bochechas
        for x in [29.0, 73.0] {
            c.fill(Path(ellipseIn: CGRect(x: x - 4, y: 63, width: 8, height: 5)),
                   with: .color(mint.opacity(mood == .error ? 0.2 : 0.55)))
        }

        if poked || mood == .compacting {
            squint(&c, at: left, ink: ink, flipped: false)
            squint(&c, at: right, ink: ink, flipped: true)
        } else {
            switch mood {
            case .sleeping:
                closedEye(&c, at: left, ink: ink)
                closedEye(&c, at: right, ink: ink)
            case .happy:
                happyEye(&c, at: left, ink: ink)
                happyEye(&c, at: right, ink: ink)
            case .error:
                crossEye(&c, at: left, ink: ink)
                crossEye(&c, at: right, ink: ink)
            case .attention:
                roundEye(&c, at: left, radius: 5.2, ink: ink, shine: true)
                roundEye(&c, at: right, radius: 5.2, ink: ink, shine: true)
            case .thinking:
                roundEye(&c, at: CGPoint(x: left.x + 1.5, y: left.y - 2.5), radius: 4, ink: ink, shine: true)
                roundEye(&c, at: CGPoint(x: right.x + 1.5, y: right.y - 2.5), radius: 4, ink: ink, shine: true)
            case .typing:
                focusedEye(&c, at: CGPoint(x: left.x, y: left.y + 1.5), ink: ink)
                focusedEye(&c, at: CGPoint(x: right.x, y: right.y + 1.5), ink: ink)
            default:
                let blink = fmod(t, 4.2) > 4.05
                if blink {
                    closedEye(&c, at: left, ink: ink)
                    closedEye(&c, at: right, ink: ink)
                } else {
                    roundEye(&c, at: left, radius: 4.2, ink: ink, shine: true)
                    roundEye(&c, at: right, radius: 4.2, ink: ink, shine: true)
                }
            }
        }
        drawMouth(&c, ink: ink)
    }

    private func drawMouth(_ c: inout GraphicsContext, ink: Color) {
        var mouth = Path()
        switch mood {
        case .happy:
            mouth.move(to: CGPoint(x: 45, y: 65))
            mouth.addQuadCurve(to: CGPoint(x: 57, y: 65), control: CGPoint(x: 51, y: 73))
            mouth.closeSubpath()
            c.fill(mouth, with: .color(ink))
            return
        case .attention:
            c.fill(Path(ellipseIn: CGRect(x: 48.5, y: 64, width: 5, height: 5.5)), with: .color(ink))
            return
        case .error:
            mouth.move(to: CGPoint(x: 46, y: 69))
            mouth.addQuadCurve(to: CGPoint(x: 56, y: 69), control: CGPoint(x: 51, y: 64))
        case .sleeping:
            c.fill(Path(ellipseIn: CGRect(x: 49, y: 65, width: 4, height: 3)), with: .color(ink.opacity(0.7)))
            return
        case .typing, .compacting:
            mouth.move(to: CGPoint(x: 48, y: 67))
            mouth.addLine(to: CGPoint(x: 54, y: 67))
        default:
            mouth.move(to: CGPoint(x: 47, y: 65.5))
            mouth.addQuadCurve(to: CGPoint(x: 55, y: 65.5), control: CGPoint(x: 51, y: 69.5))
        }
        c.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    private func roundEye(_ c: inout GraphicsContext, at p: CGPoint, radius r: CGFloat, ink: Color, shine: Bool) {
        c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(ink))
        if shine {
            c.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.15, y: p.y - r * 0.75, width: r * 0.6, height: r * 0.6)),
                   with: .color(.white))
        }
    }

    private func closedEye(_ c: inout GraphicsContext, at p: CGPoint, ink: Color) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 4, y: p.y))
        path.addQuadCurve(to: CGPoint(x: p.x + 4, y: p.y), control: CGPoint(x: p.x, y: p.y + 3.5))
        c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    private func happyEye(_ c: inout GraphicsContext, at p: CGPoint, ink: Color) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 4, y: p.y + 1.5))
        path.addQuadCurve(to: CGPoint(x: p.x + 4, y: p.y + 1.5), control: CGPoint(x: p.x, y: p.y - 5))
        c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private func focusedEye(_ c: inout GraphicsContext, at p: CGPoint, ink: Color) {
        c.fill(Path(roundedRect: CGRect(x: p.x - 4, y: p.y - 1.8, width: 8, height: 3.6), cornerRadius: 1.8), with: .color(ink))
    }

    private func squint(_ c: inout GraphicsContext, at p: CGPoint, ink: Color, flipped: Bool) {
        var path = Path()
        let d: CGFloat = flipped ? -1 : 1
        path.move(to: CGPoint(x: p.x - 3.5 * d, y: p.y - 3))
        path.addLine(to: CGPoint(x: p.x + 3 * d, y: p.y))
        path.addLine(to: CGPoint(x: p.x - 3.5 * d, y: p.y + 3))
        c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
    }

    private func crossEye(_ c: inout GraphicsContext, at p: CGPoint, ink: Color) {
        var path = Path()
        path.move(to: CGPoint(x: p.x - 3, y: p.y - 3)); path.addLine(to: CGPoint(x: p.x + 3, y: p.y + 3))
        path.move(to: CGPoint(x: p.x + 3, y: p.y - 3)); path.addLine(to: CGPoint(x: p.x - 3, y: p.y + 3))
        c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    // MARK: Efeitos ao redor

    private func drawBehind(_ c: inout GraphicsContext) {
        if case .juggling(let count) = mood { drawSatellites(&c, count: count, front: false) }
    }

    private func drawFront(_ c: inout GraphicsContext) {
        switch mood {
        case .thinking: drawThoughtDots(&c)
        case .typing: drawKeys(&c)
        case .juggling(let count): drawSatellites(&c, count: count, front: true)
        case .attention: drawExclamation(&c)
        case .error: drawRain(&c)
        case .happy: drawSparkles(&c)
        case .sleeping: drawZs(&c)
        case .compacting: drawCompactArrows(&c)
        case .idle: break
        }
    }

    private func drawThoughtDots(_ c: inout GraphicsContext) {
        for i in 0..<3 {
            let phase = (sin(t * 4 - Double(i) * 0.9) + 1) / 2
            let r = 2.4 + Double(i) * 0.9
            let point = CGPoint(x: 70 + Double(i) * 9, y: 20 - Double(i) * 6 - phase * 2)
            c.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)),
                   with: .color(mint.opacity(0.35 + 0.65 * phase)))
        }
    }

    private func drawKeys(_ c: inout GraphicsContext) {
        for i in 0..<4 {
            let pressed = Int(t * 9 + Double(i) * 1.7) % 4 == 0
            let rect = CGRect(x: 26 + Double(i) * 13, y: pressed ? 89 : 87, width: 10, height: pressed ? 3 : 5)
            c.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(mint.opacity(pressed ? 1 : 0.45)))
        }
    }

    private func drawSatellites(_ c: inout GraphicsContext, count: Int, front: Bool) {
        let shown = min(max(count, 1), 3)
        for i in 0..<shown {
            let angle = t * 2.4 + Double(i) * (2 * .pi / Double(shown))
            let depth = sin(angle)
            guard (depth >= 0) == front else { continue }
            let center = CGPoint(x: 50 + cos(angle) * 44, y: 50 + depth * 10 - 6)
            let scale = 0.8 + 0.25 * depth
            var mini = Path()
            mini.addEllipse(in: CGRect(x: center.x - 7 * scale, y: center.y - 4 * scale, width: 9 * scale, height: 9 * scale))
            mini.addEllipse(in: CGRect(x: center.x - 3 * scale, y: center.y - 7 * scale, width: 10 * scale, height: 10 * scale))
            mini.addRoundedRect(in: CGRect(x: center.x - 7 * scale, y: center.y, width: 14 * scale, height: 5 * scale),
                                cornerSize: CGSize(width: 2.5 * scale, height: 2.5 * scale))
            c.fill(mini, with: .color(mint.opacity(front ? 0.95 : 0.55)))
        }
        if count > 3, front {
            c.draw(Text("\(count)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(mint),
                   at: CGPoint(x: 90, y: 14))
        }
    }

    private func drawExclamation(_ c: inout GraphicsContext) {
        let hop = -abs(sin(t * 6)) * 4
        let orange = Color(red: 1, green: 0.66, blue: 0.3)
        c.fill(Path(roundedRect: CGRect(x: 47.5, y: 2 + hop, width: 7, height: 15), cornerRadius: 3.5), with: .color(orange))
        c.fill(Path(ellipseIn: CGRect(x: 47.5, y: 19.5 + hop, width: 7, height: 7)), with: .color(orange))
    }

    private func drawRain(_ c: inout GraphicsContext) {
        for i in 0..<3 {
            let fall = fmod(t * 1.3 + Double(i) * 0.33, 1)
            let x = 32 + Double(i) * 18
            let y = 84 + fall * 14
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y - 4))
            drop.addQuadCurve(to: CGPoint(x: x, y: y + 2.5), control: CGPoint(x: x + 3.5, y: y + 2.5))
            drop.addQuadCurve(to: CGPoint(x: x, y: y - 4), control: CGPoint(x: x - 3.5, y: y + 2.5))
            c.fill(drop, with: .color(Color(red: 0.55, green: 0.72, blue: 1).opacity(1 - fall)))
        }
    }

    private func drawSparkles(_ c: inout GraphicsContext) {
        for i in 0..<4 {
            let angle = t * 1.2 + Double(i) * .pi / 2
            let pulse = (sin(t * 5 + Double(i)) + 1) / 2
            let center = CGPoint(x: 50 + cos(angle) * 42, y: 46 + sin(angle) * 30)
            let r = 2.5 + pulse * 2.5
            var star = Path()
            star.move(to: CGPoint(x: center.x, y: center.y - r))
            star.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: center)
            star.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: center)
            star.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: center)
            star.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: center)
            c.fill(star, with: .color(mint.opacity(0.5 + 0.5 * pulse)))
        }
    }

    private func drawZs(_ c: inout GraphicsContext) {
        for i in 0..<3 {
            let rise = fmod(t * 0.35 + Double(i) / 3, 1)
            let point = CGPoint(x: 76 + rise * 14 + Double(i) * 2, y: 28 - rise * 24)
            c.draw(Text("z").font(.system(size: 9 + rise * 7, weight: .semibold, design: .rounded))
                    .foregroundStyle(mint.opacity(t == 0 ? 0.8 : 1 - rise)),
                   at: point)
            if t == 0 { break }
        }
    }

    private func drawCompactArrows(_ c: inout GraphicsContext) {
        let s = (sin(t * 3.2) + 1) / 2 * 3
        for (x, d) in [(6.0 + s, 1.0), (94.0 - s, -1.0)] {
            var arrow = Path()
            arrow.move(to: CGPoint(x: x, y: 52))
            arrow.addLine(to: CGPoint(x: x + 5 * d, y: 57))
            arrow.addLine(to: CGPoint(x: x, y: 62))
            c.stroke(arrow, with: .color(mint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Hospeda o mascote numa árvore SwiftUI separada. Assim cada quadro da animação
/// redesenha só o mascote, sem refazer o layout do painel inteiro da notch.
struct IsolatedMascot: NSViewRepresentable {
    var mood: MascotMood
    var size: CGFloat
    var animated: Bool
    var poked = false
    var tracksPointer = false
    var frameRate: Double = 30
    var pet: MascotCharacter = ThemeStore.shared.pet
    var accent: AccentTheme = ThemeStore.shared.accent

    private var mascot: MascotView {
        MascotView(mood: mood, size: size, animated: animated, poked: poked,
                   tracksPointer: tracksPointer, frameRate: frameRate, pet: pet, accent: accent)
    }

    func makeNSView(context: Context) -> NSHostingView<MascotView> {
        let view = NSHostingView(rootView: mascot)
        view.sizingOptions = []
        return view
    }

    func updateNSView(_ view: NSHostingView<MascotView>, context: Context) {
        let next = mascot
        let current = view.rootView
        guard current.mood != next.mood || current.size != next.size || current.animated != next.animated
            || current.poked != next.poked || current.tracksPointer != next.tracksPointer
            || current.frameRate != next.frameRate || current.pet != next.pet
            || current.accent != next.accent else { return }
        view.rootView = next
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<MascotView>, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

// MARK: - Mascote da notch, animado pelo Core Animation

/// Mascote pequeno da notch, visível o tempo todo. Em vez de redesenhar cada quadro no app
/// (SwiftUI + layout da janela a cada quadro), desenha uma vez um ciclo de quadros por humor e
/// entrega ao Core Animation, que toca o ciclo no servidor de renderização: o app fica parado.
struct NotchMascot: NSViewRepresentable {
    var mood: MascotMood
    var size: CGFloat
    var animated: Bool
    var poked = false
    var pet: MascotCharacter = ThemeStore.shared.pet
    var accent: AccentTheme = ThemeStore.shared.accent

    func makeNSView(context: Context) -> MascotLayerView { MascotLayerView() }

    func updateNSView(_ view: MascotLayerView, context: Context) {
        view.update(MascotLayerView.State(mood: mood, size: size, animated: animated, poked: poked,
                                          pet: pet, accent: accent))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MascotLayerView, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

@MainActor
final class MascotLayerView: NSView {
    struct State: Equatable {
        var mood: MascotMood
        var size: CGFloat
        var animated: Bool
        var poked: Bool
        var pet: MascotCharacter
        var accent: AccentTheme
        var style: MascotFrames.Style { MascotFrames.Style(pet: pet, accent: accent) }
    }

    private var state: State?
    private var scale: CGFloat = 2

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let next = window?.backingScaleFactor ?? 2
        guard next != scale else { return }
        scale = next
        let current = state
        state = nil
        if let current { update(current) }
    }

    func update(_ next: State) {
        guard next != state, let layer else { return }
        // O Echo troca de humor com uma fusão curta em vez de saltar de um ciclo para o outro.
        if let previous = state, previous.mood != next.mood, next.pet == .echo, next.animated {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.45
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "moodFade")
        }
        state = next
        setAccessibilityLabel(MascotView.accessibilityLabel(next.mood))
        layer.contentsScale = scale
        layer.removeAnimation(forKey: "loop")
        if !next.animated || next.poked {
            layer.contents = MascotFrames.image(next.style, mood: next.mood, t: 0, poked: next.poked, size: next.size, scale: scale)
            return
        }
        let loop = MascotFrames.loop(next.style, mood: next.mood, size: next.size, scale: scale)
        layer.contents = loop.frames.first
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = loop.frames
        animation.keyTimes = loop.keyTimes.map { NSNumber(value: $0) }
        animation.calculationMode = .discrete
        animation.duration = loop.duration
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: "loop")
    }
}

/// Quadros pré-desenhados do mascote, guardados por humor.
@MainActor
enum MascotFrames {
    /// Mascote e cor: quadros de um não servem para o outro.
    struct Style: Hashable {
        let pet: MascotCharacter
        let accent: AccentTheme
    }
    private struct Key: Hashable {
        let style: Style
        let mood: MascotMood
        let size: CGFloat
        let scale: CGFloat
    }
    struct Loop {
        let frames: [CGImage]
        /// Início de cada quadro (0…1) e o fim do ciclo: `frames.count + 1` valores.
        let keyTimes: [Double]
        let duration: Double
    }
    private static var cache: [Key: Loop] = [:]

    /// Quadros por segundo de cada humor: o suficiente para o movimento ler bem a 22 pt.
    /// O Echo aguardando é o único que não fica parado (as ondas seguem): é o estado em que a
    /// notch passa o dia, então vai devagar. Cada quadro novo faz o WindowServer recompor a tela.
    static func framesPerSecond(_ mood: MascotMood, pet: MascotCharacter) -> Double {
        switch mood {
        case .sleeping: 4
        case .idle where pet == .echo: 4
        default: 12
        }
    }

    /// Duração de um ciclo, escolhida para os movimentos principais fecharem a volta
    /// (o que sobra de diferença na emenda some no tamanho da notch).
    static func loopDuration(_ mood: MascotMood, pet: MascotCharacter) -> Double {
        // O Echo tem ciclos próprios, em que toda onda fecha a volta.
        if pet == .echo { return EchoRenderer.period(mood) }
        return switch mood {
        case .idle: 4.2                      // piscada
        case .sleeping: 2 * .pi / 0.9        // respiração
        case .thinking: 2.5 * .pi            // corpo (1,6) e bolhas (4)
        case .typing: 4 * .pi / 3            // pulinho |sen 12t|
        case .juggling: 2 * .pi / 1.2        // órbita (2,4)
        case .compacting: 2 * .pi / 1.6      // aperta e solta (3,2)
        case .attention: 1.6                 // tremida
        case .error: 4 / 1.3                 // chuva
        case .happy: 2 * .pi / 1.2           // brilhos
        }
    }

    static func loop(_ style: Style, mood: MascotMood, size: CGFloat, scale: CGFloat) -> Loop {
        let key = Key(style: style, mood: mood, size: size, scale: scale)
        if let loop = cache[key] { return loop }
        let duration = loopDuration(mood, pet: style.pet)
        // Aguardando, os outros só piscam; as ondas do Echo continuam se mexendo.
        let blinkOnly = mood == .idle && style.pet != .echo
        let times: [Double]
        if blinkOnly {
            // Aguardando, a respiração some a 22 pt: só a piscada troca o quadro.
            times = [0, 4.1]
        } else {
            let fps = framesPerSecond(mood, pet: style.pet)
            times = (0..<max(1, Int((duration * fps).rounded()))).map { Double($0) / fps }
        }
        let frames = times.compactMap { image(style, mood: mood, t: $0, poked: false, size: size, scale: scale) }
        let starts = blinkOnly ? [0, 4.05 / duration] : times.map { $0 / duration }
        let loop = Loop(frames: frames, keyTimes: starts + [1], duration: duration)
        if cache.count > 24 { cache.removeAll() }
        cache[key] = loop
        return loop
    }

    static func image(_ style: Style, mood: MascotMood, t: Double, poked: Bool, size: CGFloat, scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(content: Canvas { canvas, canvasSize in
            PetRenderer(pet: style.pet, mood: mood, t: t, poked: poked, accent: style.accent)
                .draw(in: &canvas, size: canvasSize)
        }.frame(width: size, height: size))
        renderer.scale = scale
        renderer.isOpaque = false
        return renderer.cgImage
    }
}
