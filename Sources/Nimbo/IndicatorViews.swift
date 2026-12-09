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
