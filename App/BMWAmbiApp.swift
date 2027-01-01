import SwiftUI

@main
struct BMWAmbiApp: App {
    var body: some Scene {
        WindowGroup { AmbiView().preferredColorScheme(.dark) }
    }
}

struct AmbiView: View {
    @State private var selected = AmbientStore.color
    @State private var message = "LED LAMP vorher schließen"
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            InteriorView(selected: selected)
                .padding(.horizontal, -18)   // Bild über die ganze Breite
            Text("Farbe").font(.system(size: 17, weight: .bold))
            row(0)
            row(3)
            Spacer(minLength: 0)
            Button { send(AmbientColor.off) } label: {
                Text("AUS").font(.system(size: 20, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Slant().fill(Color.white.opacity(0.18)))
            }
            Text(message).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(18)
        .background(Color.black.ignoresSafeArea())
        // Farbe kann auch im Widget geändert worden sein
        .onChange(of: phase) { selected = AmbientStore.color }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                stripe(Color(red: 0.31, green: 0.70, blue: 1.0))
                stripe(Color(red: 0.12, green: 0.27, blue: 0.78))
                stripe(Color(red: 0.90, green: 0.14, blue: 0.16))
                Text("BMW AMBI").font(.system(size: 28, weight: .heavy)).padding(.leading, 12)
            }
            Rectangle().fill(Color.white.opacity(0.3)).frame(height: 1)
            Text("E92 · Ambientebeleuchtung").font(.subheadline.bold()).foregroundStyle(.secondary)
        }
    }

    private func stripe(_ color: Color) -> some View {
        Slant().fill(color).frame(width: 17, height: 32)
    }

    private func row(_ start: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(AmbientColor.all[start ..< start + 3]) { item in
                Button { send(item.id) } label: {
                    Slant().fill(item.color)
                        .padding(4)
                        .overlay(Slant().stroke(Color.white, lineWidth: selected == item.id ? 2.5 : 0))
                        .frame(maxWidth: .infinity)
                        .frame(height: 78)
                }
            }
        }
    }

    private func send(_ color: Int) {
        message = "Sende..."
        Task { @MainActor in
            let ok = await LightController.shared.send(color)
            if ok { selected = color }
            message = ok ? "Gesendet" : "Beleuchtung nicht gefunden"
        }
    }
}

// Innenraum des E92; die Lichtebene wird in der gewählten Farbe darübergelegt
struct InteriorView: View {
    let selected: Int?

    var body: some View {
        if let photo = UIImage(named: "innenraum.jpg") {
            Image(uiImage: photo).resizable().scaledToFit()
                .overlay { light }
                .compositingGroup()
        }
    }

    @ViewBuilder private var light: some View {
        if let chosen = AmbientColor.all.first(where: { $0.id == selected }),
           let layer = UIImage(named: "licht.png") {
            Image(uiImage: layer).renderingMode(.template).resizable()
                .foregroundStyle(chosen.color)
                .blendMode(.plusLighter)
        }
    }
}
