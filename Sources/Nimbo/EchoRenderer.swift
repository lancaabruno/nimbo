import SwiftUI
import NimboCore

/// Echo: o quinto mascote, um orbe de ondas circulares. Um núcleo de luz, quatro marcas em cruz
/// e anéis de ondas sobrepostos que respiram, giram e reagem ao humor dos agentes. Desenhado em
/// código num espaço de 100 × 100, na cor do tema; laranja na atenção, cinza-azulado no erro.
///
/// Todo movimento é múltiplo inteiro de `2π / period(mood)`: o ciclo pré-desenhado da notch
/// fecha a volta sem emenda.
struct EchoRenderer {
    /// Humores em cena e o peso de cada um (somam 1). Trocar de humor não salta: o novo entra
    /// com peso crescente enquanto o anterior sai, e as ondas, a cor e os efeitos se misturam.
    let moods: [(mood: MascotMood, weight: Double)]
    let t: Double
    /// Segundos desde a cutucada (nil sem cutucada recente).
    let pokeAge: Double?
    let look: CGVector
    let accent: AccentTheme

    private static let orange = (r: 1.0, g: 0.66, b: 0.3)
    private static let slate = (r: 0.62, g: 0.68, b: 0.82)

    /// Duração da mistura entre humores e da cutucada.
    static let blendDuration = 0.7
    static let pokeDuration = 0.9

    init(mood: MascotMood, t: Double, poked: Bool, look: CGVector, accent: AccentTheme) {
        self.init(moods: [(mood, 1)], t: t, pokeAge: poked ? 0.18 : nil, look: look, accent: accent)
    }

    init(moods: [(mood: MascotMood, weight: Double)], t: Double, pokeAge: Double?, look: CGVector, accent: AccentTheme) {
        let total = moods.reduce(0) { $0 + max(0, $1.weight) }
        self.moods = total > 0 ? moods.map { ($0.mood, max(0, $0.weight) / total) } : [(.idle, 1)]
        self.t = t
        self.pokeAge = pokeAge
        self.look = look
        self.accent = accent
    }

    /// Duração de um ciclo de cada humor, em segundos.
    static func period(_ mood: MascotMood) -> Double {
        switch mood {
        case .idle: 6
        case .thinking: 4
        case .typing: 2
        case .juggling: 4
        case .compacting: 3
        case .attention: 1.6
        case .error: 4
        case .happy: 3
        case .sleeping: 8
        }
    }

    /// Pesos de uma sequência de trocas de humor. Cada troca entra por cima da mistura que já
    /// estava na tela, então uma troca no meio de outra continua de onde estava.
    /// - `changes`: humores na ordem em que chegaram, com o instante de cada troca.
    static func weights(_ changes: [(mood: MascotMood, at: Double)], now: Double) -> [(mood: MascotMood, weight: Double)] {
        guard let first = changes.first else { return [(.idle, 1)] }
        var mix: [(mood: MascotMood, weight: Double)] = [(first.mood, 1)]
        for change in changes.dropFirst() {
            let e = ease((now - change.at) / blendDuration)
            mix = mix.map { ($0.mood, $0.weight * (1 - e)) } + [(change.mood, e)]
        }
        return mix.filter { $0.weight > 0.001 }
    }

    /// Suave nas duas pontas (smootherstep).
    static func ease(_ x: Double) -> Double {
        let p = min(1, max(0, x))
        return p * p * p * (p * (p * 6 - 15) + 10)
    }

    // MARK: Mistura

    private func phase(_ mood: MascotMood) -> Double { 2 * .pi * t / Self.period(mood) }

    private func weight(where match: (MascotMood) -> Bool) -> Double {
        moods.reduce(0) { $0 + (match($1.mood) ? $1.weight : 0) }
    }

    private func mix(_ value: (MascotMood) -> Double) -> Double {
        moods.reduce(0) { $0 + value($1.mood) * $1.weight }
    }

    private func rgb(_ mood: MascotMood) -> (r: Double, g: Double, b: Double) {
        switch mood {
        case .attention: return Self.orange
        case .error: return Self.slate
        default: return accent.rgb
        }
    }

    private var color: Color {
        Color(red: mix { rgb($0).r }, green: mix { rgb($0).g }, blue: mix { rgb($0).b })
    }

    /// Envelope da cutucada: sobe rápido e assenta devagar.
    private var pokeAmount: Double {
        guard let age = pokeAge, age >= 0, age < Self.pokeDuration else { return 0 }
        if age < 0.1 { return Self.ease(age / 0.1) }
        return 1 - Self.ease((age - 0.1) / (Self.pokeDuration - 0.1))
    }

    /// Espessura mínima de traço, em pontos reais, para as ondas continuarem visíveis a 22 pt.
    private var unit: CGFloat = 1

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        var renderer = self
        renderer.unit = min(size.width, size.height) / 100
        let unit = renderer.unit
        canvas.translateBy(x: (size.width - 100 * unit) / 2, y: (size.height - 100 * unit) / 2)
        canvas.scaleBy(x: unit, y: unit)
        renderer.drawOrb(&canvas)
    }

    /// Largura de traço em unidades do desenho, nunca mais fina que `points` na tela.
    private func line(_ base: CGFloat, atLeast points: CGFloat = 0.7) -> CGFloat {
        max(base, points / max(0.01, unit))
    }

    private static func dim(_ mood: MascotMood) -> Double {
        switch mood {
        case .sleeping: 0.45
        case .error: 0.75
        default: 1
        }
    }

    // MARK: Orbe

    private func drawOrb(_ c: inout GraphicsContext) {
        let center = CGPoint(x: 50 + look.dx * 3, y: 50 + look.dy * 3)
        let color = color
        var orb = c
        orb.opacity = mix(Self.dim)

        // Brilho de fundo: um disco escuro na cor do tema, como luz dentro do vidro.
        orb.fill(Path(ellipseIn: CGRect(x: center.x - 38, y: center.y - 38, width: 76, height: 76)),
                 with: .radialGradient(Gradient(colors: [color.opacity(0.22), color.opacity(0.06), .clear]),
                                       center: center, startRadius: 0, endRadius: 40))

        drawTicks(&orb, center, color)
        drawRipples(&orb, center, color)
        drawWaves(&orb, center, color)
        drawThinkingArc(&orb, center, color)
        drawSatellites(&orb, center, color)
        drawCore(&orb, center, color)
    }

    /// Quatro marcas em cruz entre o núcleo e as ondas; giram devagar enquanto pensa.
    /// Na mistura, as marcas paradas e as que giram trocam de opacidade (escalar o ângulo pelo
    /// peso faria as marcas girarem rápido demais, porque a fase cresce com o relógio).
    private func drawTicks(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        let thinking = weight { $0 == .thinking }
        let spin = fmod(phase(.thinking) / 4, .pi / 2)
        for (angle, strength) in [(0.0, 1 - thinking), (spin, thinking)] where strength > 0.001 {
            for i in 0..<4 {
                let a = Double(i) * .pi / 2 + angle
                var tick = Path()
                tick.move(to: CGPoint(x: p.x + cos(a) * 17, y: p.y + sin(a) * 17))
                tick.addLine(to: CGPoint(x: p.x + cos(a) * 23, y: p.y + sin(a) * 23))
                c.stroke(tick, with: .color(color.opacity(0.4 * strength)), style: StrokeStyle(lineWidth: line(1.2), lineCap: .round))
            }
        }
    }

    /// Uma onda: o raio varia com harmônicos inteiros do ângulo (forma fechada) e fases que
    /// andam com o ciclo.
    private struct Harmonic {
        let k: Double        // lóbulos ao redor do círculo
        let amplitude: Double
        let speed: Double    // voltas de fase por ciclo (inteiro, para fechar a volta)
        let offset: Double
    }

    private func harmonics(_ mood: MascotMood) -> [Harmonic] {
        let w = phase(mood)
        switch mood {
        case .idle:
            let breath = 0.5 + 0.5 * sin(w)
            return [Harmonic(k: 3, amplitude: 2 + breath, speed: 1, offset: 0),
                    Harmonic(k: 5, amplitude: 1.4, speed: -1, offset: 1.3)]
        case .thinking:
            return [Harmonic(k: 4, amplitude: 3.2 + sin(2 * w), speed: 1, offset: 0),
                    Harmonic(k: 7, amplitude: 1.6, speed: -2, offset: 0.7)]
        case .typing:
            let burst = abs(sin(3 * w))
            return [Harmonic(k: 8, amplitude: 1.5 + 3.5 * burst, speed: 2, offset: 0),
                    Harmonic(k: 13, amplitude: 1 + 1.5 * burst, speed: -3, offset: 2.1),
                    Harmonic(k: 3, amplitude: 1.5, speed: 1, offset: 0.4)]
        case .juggling(let count):
            return [Harmonic(k: Double(min(max(count, 2), 6)), amplitude: 4, speed: 1, offset: 0),
                    Harmonic(k: 9, amplitude: 1.2, speed: -2, offset: 1)]
        case .compacting:
            return [Harmonic(k: 6, amplitude: 2.5 * (0.5 + 0.5 * cos(w)), speed: 1, offset: 0)]
        case .attention:
            let pulse = abs(sin(w))
            return [Harmonic(k: 5, amplitude: 2 + 4 * pulse, speed: 1, offset: 0),
                    Harmonic(k: 11, amplitude: 1.5 * pulse, speed: -1, offset: 0.9)]
        case .error:
            return [Harmonic(k: 2, amplitude: 1.6, speed: 1, offset: 0),
                    Harmonic(k: 9, amplitude: 0.9, speed: -1, offset: 2)]
        case .happy:
            // Concluído: as ondas assentam num círculo quase perfeito, que respira.
            let settle = 0.5 + 0.5 * cos(w)
            return [Harmonic(k: 4, amplitude: 1 + 1.5 * settle, speed: 1, offset: 0)]
        case .sleeping:
            return [Harmonic(k: 3, amplitude: 1.2, speed: 1, offset: 0)]
        }
    }

    /// Escala do raio: compactando, o orbe aperta e solta; dormindo, respira devagar.
    private func radiusScale(_ mood: MascotMood) -> Double {
        let w = phase(mood)
        switch mood {
        case .compacting: return 1 - 0.16 * (0.5 - 0.5 * cos(w))
        case .sleeping: return 0.94 + 0.03 * sin(w)
        case .happy: return 1 + 0.03 * (0.5 + 0.5 * cos(w))
        default: return 1
        }
    }

    private func drawWaves(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        let layers: [(radius: Double, opacity: Double, width: CGFloat, shift: Double)] = [
            (36, 0.95, 1.4, 0), (34, 0.6, 1.1, 1.1), (38.5, 0.4, 0.9, 2.3), (32, 0.28, 0.8, 3.6),
        ]
        // Cada humor desenha a sua forma; a onda na tela é a média ponderada das formas.
        let shapes = moods.map { (harmonics: harmonics($0.mood), phase: phase($0.mood), scale: radiusScale($0.mood), weight: $0.weight) }
        let poke = pokeAmount
        let wobble = poke * 5 * cos((pokeAge ?? 0) * 16)
        let dashed = weight { $0 == .error }
        for layer in layers {
            var path = Path()
            let steps = 144
            for s in 0...steps {
                let a = Double(s) / Double(steps) * 2 * .pi
                var r = 0.0
                for shape in shapes {
                    var own = layer.radius * shape.scale
                    for h in shape.harmonics {
                        own += h.amplitude * sin(h.k * a + h.speed * shape.phase + h.offset + layer.shift)
                    }
                    r += own * shape.weight
                }
                if poke > 0 { r += wobble * sin(6 * a + layer.shift) }
                let point = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
                if s == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            let width = line(layer.width)
            // Brilho largo e fraco por baixo, traço fino por cima. No erro o traço vira
            // tracejado, misturado aos poucos com o contínuo.
            c.stroke(path, with: .color(color.opacity(layer.opacity * 0.18)), lineWidth: width * 3.5)
            if dashed < 1 {
                c.stroke(path, with: .color(color.opacity(layer.opacity * (1 - dashed))),
                         style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            if dashed > 0 {
                c.stroke(path, with: .color(color.opacity(layer.opacity * dashed)),
                         style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: [5, 3.5]))
            }
        }
    }

    /// Ondas que saem do orbe: atenção (duas por ciclo), concluído (uma) e cutucada.
    private func drawRipples(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        var ripples: [(progress: Double, strength: Double)] = []
        let attention = weight { $0 == .attention }
        if attention > 0 {
            let cycle = t / Self.period(.attention)
            ripples += [(fmod(cycle, 1), attention), (fmod(cycle + 0.5, 1), attention)]
        }
        let happy = weight { $0 == .happy }
        if happy > 0 { ripples.append((fmod(t / Self.period(.happy), 1), happy)) }
        if let age = pokeAge, age >= 0, age < Self.pokeDuration {
            ripples.append((age / Self.pokeDuration, 1))
        }
        for ripple in ripples {
            let r = 36 + ripple.progress * 13
            let opacity = (1 - ripple.progress) * 0.55 * ripple.strength
            c.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                     with: .color(color.opacity(opacity)), lineWidth: line(1.2 * (1 - ripple.progress) + 0.3))
        }
    }

    /// Pensando: um cometa de luz percorre o anel.
    private func drawThinkingArc(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        let strength = weight { $0 == .thinking }
        guard strength > 0 else { return }
        let head = phase(.thinking)
        for i in 0..<10 {
            let a = head - Double(i) * 0.09
            let r = 41.5
            let dot = CGRect(x: p.x + cos(a) * r - 1.6, y: p.y + sin(a) * r - 1.6, width: 3.2, height: 3.2)
            c.fill(Path(ellipseIn: dot), with: .color(color.opacity(0.9 * (1 - Double(i) / 10) * strength)))
        }
    }

    /// Subagentes: um ponto de luz para cada um (até seis), em órbita sobre o anel.
    private func drawSatellites(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        for entry in moods {
            guard case .juggling(let count) = entry.mood else { continue }
            let shown = min(max(count, 1), 6)
            // Entram do anel para fora e voltam para ele ao sair.
            let orbit = 36 + 8 * entry.weight
            for i in 0..<shown {
                let a = phase(entry.mood) + Double(i) * 2 * .pi / Double(shown)
                let center = CGPoint(x: p.x + cos(a) * orbit, y: p.y + sin(a) * orbit)
                c.fill(Path(ellipseIn: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9)),
                       with: .color(color.opacity(0.2 * entry.weight)))
                c.fill(Path(ellipseIn: CGRect(x: center.x - 2.4, y: center.y - 2.4, width: 4.8, height: 4.8)),
                       with: .color(color.opacity(entry.weight)))
            }
            if count > 6 {
                c.draw(Text("\(count)").font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(color.opacity(entry.weight)),
                       at: CGPoint(x: 90, y: 10))
            }
        }
    }

    private func pulse(_ mood: MascotMood) -> Double {
        let w = phase(mood)
        switch mood {
        case .typing: return abs(sin(3 * w))
        case .attention: return abs(sin(w))
        case .error: return 0.3 + 0.3 * (0.5 + 0.5 * sin(w))
        case .sleeping: return 0.2 + 0.2 * sin(w)
        default: return 0.5 + 0.5 * sin(w)
        }
    }

    /// Núcleo: um ponto de luz com um anel fino em volta; pulsa com o ritmo do humor.
    private func drawCore(_ c: inout GraphicsContext, _ p: CGPoint, _ color: Color) {
        let pulse = min(1, mix(pulse) + pokeAmount * 0.8)
        let glow = 9 + pulse * 3
        c.fill(Path(ellipseIn: CGRect(x: p.x - glow, y: p.y - glow, width: glow * 2, height: glow * 2)),
               with: .radialGradient(Gradient(colors: [color.opacity(0.55), color.opacity(0)]),
                                     center: p, startRadius: 0, endRadius: glow))
        c.stroke(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)),
                 with: .color(color.opacity(0.75)), lineWidth: line(1.3))
        let core = 3.6 + pulse * 0.8
        let brightness = mix { $0 == .error ? 0.6 : 0.95 }
        c.fill(Path(ellipseIn: CGRect(x: p.x - core, y: p.y - core, width: core * 2, height: core * 2)),
               with: .color(.white.opacity(brightness)))
    }
}
