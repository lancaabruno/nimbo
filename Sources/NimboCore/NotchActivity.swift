import Foundation

/// Quem fica com o lugar ao lado da câmera quando mais de uma coisa está ao vivo.
/// Indicadores do sistema (volume, brilho) na frente de tudo: duram um instante e respondem
/// a uma tecla. Depois a atividade ao vivo, a música e os agentes.
public enum ActivityPriority: Int, Comparable, CaseIterable, Sendable {
    case systemIndicator = 0
    case liveActivity = 1
    case music = 2
    case agents = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Um conteúdo ao vivo candidato ao lugar na notch, inclusive recolhida. Cada fonte
/// (foco, tomada, player, agentes) monta este valor; a view só desenha o escolhido.
public struct NotchActivity: Equatable, Identifiable, Sendable {
    /// A fonte do conteúdo, que decide o desenho na notch.
    public enum Kind: String, Equatable, Sendable {
        case charging, focus, music, agent
        case volume, brightness, bluetooth, focusMode, mirroring

        /// Avisos do sistema que o Nimbo mostra no lugar dos do macOS.
        public var isSystemIndicator: Bool {
            switch self {
            case .volume, .brightness, .bluetooth, .focusMode, .mirroring: true
            case .charging, .focus, .music, .agent: false
            }
        }
    }

    public let kind: Kind
    public let priority: ActivityPriority
    /// Símbolo à esquerda da câmera, quando a fonte não tem imagem própria (capa, mascote).
    public let symbol: String
    /// Texto curto à direita da câmera. `nil` quando aquele lado é só um indicador.
    public let detail: String?
    public let accessibilityLabel: String
    /// Nível de 0 a 1 desenhado como barra à direita da câmera (volume, brilho).
    public let level: Double?

    public var id: String { kind.rawValue }

    public init(kind: Kind, priority: ActivityPriority, symbol: String,
                detail: String? = nil, level: Double? = nil, accessibilityLabel: String) {
        self.kind = kind
        self.priority = priority
        self.symbol = symbol
        self.detail = detail
        self.level = level.map { min(1, max(0, $0)) }
        self.accessibilityLabel = accessibilityLabel
    }

    /// Quanto a notch recolhida cresce para caber este conteúdo. A notch recolhida só tem folga
    /// para o mascote e a bateria, e cresce dos dois lados para a câmera continuar no centro:
    /// cada lado recebe metade, então o indicador pede o dobro da largura que ocupa.
    public var collapsedExtraWidth: CGFloat {
        switch kind {
        case .agent: 0
        case .music: 32
        case .charging: 56
        case .focus: 64
        case .volume, .brightness: 84
        case .focusMode, .mirroring: 150
        case .bluetooth: 190
        }
    }

    /// Quanto mais alta a notch recolhida fica para o aviso respirar: 5% da altura.
    public static let systemIndicatorHeightGrowth: CGFloat = 0.05

    public func collapsedHeight(header: CGFloat) -> CGFloat {
        kind.isSystemIndicator ? (header * (1 + Self.systemIndicatorHeightGrowth)).rounded() : header
    }
}

public enum NotchActivityResolver {
    /// O conteúdo na frente: a maior prioridade entre as candidatas, preservando a ordem
    /// recebida quando duas empatam.
    public static func front(of candidates: [NotchActivity]) -> NotchActivity? {
        candidates.min { $0.priority < $1.priority }
    }
}
