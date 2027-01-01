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
        VStack(spacing: 16) {
            Text("BMW AMBI").font(.system(size: 28, weight: .heavy)).tracking(4)
            InteriorView(selected: selected)
            row(0)
            row(3)
            Button { send(AmbientColor.off) } label: {
                Text("AUS").font(.system(size: 20, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Slant().fill(Color.white.opacity(0.25)))
            }
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255).ignoresSafeArea())
        // Farbe kann auch im Widget geändert worden sein
        .onChange(of: phase) { selected = AmbientStore.color }
    }

    private func row(_ start: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(AmbientColor.all[start ..< start + 3]) { item in
                Button { send(item.id) } label: {
                    Slant().fill(item.color).frame(maxWidth: .infinity).frame(height: 60)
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

// Innenraum-Foto, die Lichtleisten leuchten in der gewählten Farbe
struct InteriorView: View {
    let selected: Int?

    // Punkte im Originalfoto (Ausschnitt 2212 x 1350, beginnt bei y = 150)
    private let strips: [[CGPoint]] = [
        // Tür oben
        [CGPoint(x: 1385, y: 612), CGPoint(x: 1520, y: 628), CGPoint(x: 1700, y: 648),
         CGPoint(x: 1850, y: 668), CGPoint(x: 1975, y: 690)],
        // Armaturenbrett rechts
        [CGPoint(x: 1068, y: 652), CGPoint(x: 1180, y: 630), CGPoint(x: 1280, y: 606), CGPoint(x: 1335, y: 596)],
        // Armaturenbrett links
        [CGPoint(x: 95, y: 822), CGPoint(x: 250, y: 790), CGPoint(x: 420, y: 765), CGPoint(x: 505, y: 775)]
    ]

    var body: some View {
        if let photo = UIImage(named: "innenraum.jpg") {
            Image(uiImage: photo).resizable().scaledToFit()
                .overlay { GeometryReader { geo in light(geo.size) } }
        }
    }

    @ViewBuilder private func light(_ size: CGSize) -> some View {
        if let chosen = AmbientColor.all.first(where: { $0.id == selected }) {
            let path = Path { p in
                for points in strips {
                    p.addLines(points.map {
                        CGPoint(x: $0.x / 2212 * size.width, y: ($0.y - 150) / 1350 * size.height)
                    })
                }
            }
            path.stroke(chosen.color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .shadow(color: chosen.color, radius: 3)
                .shadow(color: chosen.color, radius: 8)
        }
    }
}
