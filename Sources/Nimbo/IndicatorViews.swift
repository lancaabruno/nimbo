import SwiftUI
import NimboCore

/// Barra de nível do volume e do brilho, à direita da câmera.
struct LevelBar: View {
    let level: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color(white: 0.25))
            Capsule().fill(Palette.accent).frame(width: 50 * level)
        }
        .frame(width: 50, height: 5)
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

/// Pedido de AirDrop no Nimbus: aceitar e recusar respondem ao aviso do macOS.
struct AirDropCard: View {
    let request: AirDropRequest
    var monitor: AirDropMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "airplayaudio").symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Palette.accent)
                Text("AirDrop").font(.system(size: 11, weight: .semibold))
                Spacer(minLength: 4)
                Button { monitor.dismiss() } label: {
                    Text(L10n.t("Responder no aviso", "Answer in the alert"))
                        .font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
                .help(L10n.t("Fecha aqui e deixa o pedido no aviso do macOS",
                             "Close here and leave the request in the macOS alert"))
            }
            Text(request.message.isEmpty ? L10n.t("Alguém quer enviar um item por AirDrop.",
                                                  "Someone wants to send you an item over AirDrop.")
                                         : request.message)
                .font(.system(size: 12))
                .foregroundStyle(Color(white: 0.9))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button { monitor.accept() } label: {
                    Text(L10n.t("Aceitar", "Accept")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8))
                }
                .keyboardShortcut(.defaultAction)
                if request.canDecline {
                    Button { monitor.decline() } label: {
                        Text(L10n.t("Recusar", "Decline")).font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 26)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.3)))
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .panelCard(cornerRadius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.t("Pedido de AirDrop", "AirDrop request"))
    }
}

/// O item escolhido para a notch recolhida quando nada está ao vivo (Ajustes → Geral → Notch).
struct CollapsedItemView: View {
    let item: CollapsedItem
    let date: Date
    var model: AppModel

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            Text(text).font(.system(size: 11, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
        }
        .frame(maxWidth: item.contentWidth, alignment: .trailing)
        .accessibilityHidden(true)
    }

    private var symbol: String? {
        switch item {
        case .weather: model.weather.forecast?.condition.symbol
        case .timer: model.focus.isRunning ? "circle.dotted.circle.fill" : "timer"
        case .focusMode: model.indicators.focusMode?.symbol
        case .battery, .date, .clock: nil
        }
    }

    private var text: String {
        switch item {
        case .weather: model.weather.forecast.map { "\(Int($0.current.temperature_2m.rounded()))°" } ?? ""
        case .timer: model.focus.display
        case .focusMode: model.indicators.focusMode?.name ?? ""
        case .date: date.formatted(.dateTime.weekday(.abbreviated).day().locale(L10n.current.locale))
        case .clock: date.formatted(date: .omitted, time: .shortened)
        case .battery: model.power.label
        }
    }

    /// Para o VoiceOver, no rótulo único do cabeçalho.
    static func accessibilityLabel(for item: CollapsedItem, at date: Date, model: AppModel) -> String? {
        switch item {
        case .battery: nil // a bateria já está no rótulo
        case .weather: model.weather.forecast.map {
            "\($0.condition.label), \(Int($0.current.temperature_2m.rounded()))°" }
        case .timer: L10n.t("Timer de foco \(model.focus.display)", "Focus timer \(model.focus.display)")
        case .focusMode: model.indicators.focusMode.map { L10n.t("\($0.name) ativado", "\($0.name) on") }
        case .date: date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(L10n.current.locale))
        case .clock: date.formatted(date: .omitted, time: .shortened)
        }
    }
}
