import NimboCore
import SwiftUI

/// Cor de destaque num espectro, com as cores clássicas como atalhos. Arrastar mostra a cor
/// ao vivo em `preview` e só salva ao soltar: cada cor nova redesenha o mascote da notch.
struct AccentSpectrumPicker: View {
    @Binding var preview: AccentTheme?
    @State private var dragHue: Double?

    init(preview: Binding<AccentTheme?> = .constant(nil)) { _preview = preview }

    private var store: ThemeStore { .shared }
    private var shown: AccentTheme { dragHue.map { AccentTheme(hue: $0) } ?? store.accent }

    private static let stops: [Color] = stride(from: 0.0, through: 1.0, by: 1.0 / 12).map { AccentTheme(hue: min($0, 0.999)).color }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            spectrum
            HStack(spacing: 10) {
                ForEach(AccentTheme.presets) { preset in swatch(preset) }
                Spacer(minLength: 0)
                Text(shown.name).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private var spectrum: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: Self.stops, startPoint: .leading, endPoint: .trailing))
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12)))
                Circle().fill(shown.color)
                    .frame(width: 24, height: 24)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    .offset(x: shown.hue * (width - 24))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let hue = min(0.999, max(0, (value.location.x - 12) / (width - 24)))
                    dragHue = hue
                    preview = AccentTheme(hue: hue)
                }
                .onEnded { _ in
                    if let dragHue { store.accent = AccentTheme(hue: dragHue) }
                    dragHue = nil
                    preview = nil
                })
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(L10n.t("Cor de destaque", "Accent color"))
        .accessibilityValue(shown.name)
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 10.0 / 360 : -10.0 / 360
            store.accent = AccentTheme(hue: store.accent.hue + step)
        }
    }

    private func swatch(_ option: AccentTheme) -> some View {
        let selected = shown == option
        return Button { store.accent = option } label: {
            Circle().fill(option.color)
                .frame(width: 20, height: 20)
                .overlay(Circle().stroke(Color.primary.opacity(selected ? 0.9 : 0), lineWidth: 2).padding(-3))
                .padding(3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(option.name)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Os mascotes lado a lado, no preto da notch, com o escolhido em destaque.
struct MascotPicker: View {
    var accent: AccentTheme? = nil
    var size: CGFloat = 56

    private var store: ThemeStore { .shared }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(MascotCharacter.allCases) { pet in card(pet) }
        }
    }

    private func card(_ pet: MascotCharacter) -> some View {
        let selected = store.pet == pet
        let color = accent ?? store.accent
        return Button { store.pet = pet } label: {
            VStack(spacing: 6) {
                MascotView(mood: selected ? .happy : .idle, size: size, animated: selected, pet: pet, accent: color)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? color.color : Color.clear, lineWidth: 2))
                Text(pet.name).font(.system(size: 12, weight: .semibold))
                Text(pet.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(pet.name), \(pet.summary)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
