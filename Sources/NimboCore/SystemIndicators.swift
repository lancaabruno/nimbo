import Foundation

// MARK: - Volume e brilho

/// Passos das teclas de volume e brilho, como no macOS: 16 por padrão, 64 com ⌥⇧.
public enum LevelStep {
    public static func next(from value: Double, up: Bool, fine: Bool) -> Double {
        let steps = fine ? 64.0 : 16.0
        // Arredonda para o degrau mais próximo antes de andar, para um valor solto (ex.: 0,52
        // vindo de um slider) não parar entre dois degraus.
        let current = (min(1, max(0, value)) * steps).rounded()
        return min(steps, max(0, current + (up ? 1 : -1))) / steps
    }

    /// Símbolo do alto-falante para o nível, como o do macOS.
    public static func speakerSymbol(level: Double, muted: Bool) -> String {
        if muted || level <= 0.001 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}

// MARK: - Bluetooth

public enum BluetoothBattery {
    /// Lê a carga de um dispositivo na saída de `system_profiler SPBluetoothDataType -json`.
    /// Fones trazem esquerda/direita/estojo; o aviso mostra a menor entre os fones, ou a principal.
    public static func level(in json: Data, address: String) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        let wanted = normalize(address)
        for section in sections {
            for device in section["device_connected"] as? [[String: Any]] ?? [] {
                for info in device.values.compactMap({ $0 as? [String: Any] })
                where normalize(info["device_address"] as? String ?? "") == wanted {
                    let percent = { (key: String) in
                        (info[key] as? String).flatMap { Int($0.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) }
                    }
                    let buds = [percent("device_batteryLevelLeft"), percent("device_batteryLevelRight")].compactMap { $0 }
                    return buds.min() ?? percent("device_batteryLevelMain") ?? percent("device_batteryLevel")
                }
            }
        }
        return nil
    }

    private static func normalize(_ address: String) -> String {
        address.uppercased().replacingOccurrences(of: "-", with: ":")
    }
}

// MARK: - Foco do macOS

/// O modo de foco ativo, lido dos arquivos do macOS em ~/Library/DoNotDisturb/DB.
public struct FocusModeInfo: Equatable, Sendable {
    public let identifier: String
    public let name: String
    public let symbol: String

    public init(identifier: String, name: String, symbol: String) {
        self.identifier = identifier
        self.name = name
        self.symbol = symbol
    }

    /// `assertions` é o Assertions.json (o que está ligado agora); `configurations`, o
    /// ModeConfigurations.json (nome e símbolo de cada modo). O formato muda entre versões do
    /// macOS, então a leitura procura as chaves em qualquer nível em vez de seguir um caminho fixo.
    public static func active(assertions: Data, configurations: Data?) -> FocusModeInfo? {
        guard let root = try? JSONSerialization.jsonObject(with: assertions) else { return nil }
        // Só `storeAssertionRecords` é o que está ligado; `storeInvalidationRecords` guarda os
        // focos já desligados, com o mesmo formato.
        guard let identifier = values(forKey: "storeAssertionRecords", in: root)
            .lazy.compactMap({ firstString(forKey: "assertionDetailsModeIdentifier", in: $0) }).first
        else { return nil }
        var name: String?
        var symbol: String?
        if let configurations, let config = try? JSONSerialization.jsonObject(with: configurations),
           let mode = object(where: { $0["modeIdentifier"] as? String == identifier && $0["name"] != nil }, in: config) {
            name = mode["name"] as? String
            symbol = mode["symbolImageName"] as? String
        }
        return FocusModeInfo(identifier: identifier,
                             name: name ?? fallbackName(for: identifier),
                             symbol: symbol ?? fallbackSymbol(for: identifier))
    }

    static func fallbackName(for identifier: String) -> String {
        switch identifier {
        case "com.apple.donotdisturb.mode.default": L10n.t("Não perturbe", "Do Not Disturb")
        case "com.apple.sleep.sleep-mode": L10n.t("Sono", "Sleep")
        case "com.apple.focus.work": L10n.t("Trabalho", "Work")
        case "com.apple.focus.personal-time": L10n.t("Pessoal", "Personal")
        case "com.apple.donotdisturb.mode.driving": L10n.t("Dirigindo", "Driving")
        default: L10n.t("Foco", "Focus")
        }
    }

    static func fallbackSymbol(for identifier: String) -> String {
        switch identifier {
        case "com.apple.sleep.sleep-mode": "bed.double.fill"
        case "com.apple.focus.work": "person.lanyardcard.fill"
        case "com.apple.focus.personal-time": "person.fill"
        case "com.apple.donotdisturb.mode.driving": "car.fill"
        default: "moon.fill"
        }
    }

    private static func firstString(forKey key: String, in value: Any) -> String? {
        if let dict = value as? [String: Any] {
            if let found = dict[key] as? String { return found }
            for child in dict.values { if let found = firstString(forKey: key, in: child) { return found } }
        } else if let array = value as? [Any] {
            for child in array { if let found = firstString(forKey: key, in: child) { return found } }
        }
        return nil
    }

    private static func values(forKey key: String, in value: Any) -> [Any] {
        if let dict = value as? [String: Any] {
            return (dict[key].map { [$0] } ?? []) + dict.filter { $0.key != key }.values.flatMap { values(forKey: key, in: $0) }
        } else if let array = value as? [Any] {
            return array.flatMap { values(forKey: key, in: $0) }
        }
        return []
    }

    private static func object(where match: ([String: Any]) -> Bool, in value: Any) -> [String: Any]? {
        if let dict = value as? [String: Any] {
            if match(dict) { return dict }
            for child in dict.values { if let found = object(where: match, in: child) { return found } }
        } else if let array = value as? [Any] {
            for child in array { if let found = object(where: match, in: child) { return found } }
        }
        return nil
    }
}

// MARK: - Itens da barra de menus

/// Itens do Centro de Controle que o Nimbo passa a mostrar na notch. Enquanto o Nimbo cuida
/// de um deles, o item do sistema fica "Não mostrar na barra de menus"; desligado no Nimbo,
/// volta ao valor que tinha antes.
public enum ControlCenterItem: String, CaseIterable, Sendable {
    case sound = "Sound"
    case display = "Display"
    case focusModes = "FocusModes"
    case screenMirroring = "ScreenMirroring"

    /// Valor de `com.apple.controlcenter` (currentHost) para "Não mostrar na barra de menus".
    public static let hiddenValue = 8

    /// O valor a gravar, ou `nil` para não mexer. `original` é o valor salvo quando o Nimbo
    /// assumiu o item (`nil` se a chave não existia).
    public static func plan(managed: Bool, current: Int?, original: Int??) -> Change {
        if managed {
            if current == hiddenValue { return original == nil ? .remember(current) : .none }
            return .hide(rememberingOriginal: original == nil ? .some(current) : nil)
        }
        guard let original else { return .none }
        return current == original ? .forget : .restore(original)
    }

    public enum Change: Equatable, Sendable {
        case none
        /// Já estava escondido pelo usuário: só guarda, para não "restaurar" algo diferente depois.
        case remember(Int?)
        case hide(rememberingOriginal: Int??)
        case restore(Int?)
        case forget
    }
}

// MARK: - AirDrop

/// Um pedido de AirDrop lido do aviso do macOS.
public enum AirDropPrompt {
    public static let acceptWords = ["accept", "aceitar", "aceptar", "accepter", "akzeptieren"]
    public static let declineWords = ["decline", "recusar", "rechazar", "refuser", "ablehnen"]

    /// O aviso é de AirDrop quando algum texto menciona AirDrop e há uma ação de aceitar.
    public static func isAirDrop(texts: [String], actions: [String]) -> Bool {
        texts.contains { $0.localizedCaseInsensitiveContains("AirDrop") }
            && actions.contains { matches($0, acceptWords) }
    }

    /// Texto da mensagem, sem o título "AirDrop".
    public static func message(from texts: [String]) -> String {
        let lines = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.caseInsensitiveCompare("AirDrop") != .orderedSame }
        var seen = Set<String>()
        return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
    }

    /// Nome de ação do AX: botões vêm como título; ações de aviso, como "Name:Accept\nTarget:…".
    public static func actionTitle(_ raw: String) -> String {
        if raw.hasPrefix("Name:") {
            let body = raw.dropFirst(5)
            return String(body.split(separator: "\n", maxSplits: 1).first ?? body)
        }
        return raw
    }

    public static func matches(_ action: String, _ words: [String]) -> Bool {
        let title = actionTitle(action).lowercased()
        return words.contains { title.hasPrefix($0) }
    }
}
