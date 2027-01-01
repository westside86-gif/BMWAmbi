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
    @AppStorage("ambientLog") private var log = ""
    @AppStorage("brightness") private var brightness = 100.0
    @AppStorage("mEffect14") private var mEffect = 14
    @State private var busy = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 10) {
            header
            picture
                .padding(.horizontal, -18)   // Bild über die ganze Breite
            Text("Farbe").font(.system(size: 17, weight: .bold))
            row(0)
            row(3)
            mColors
            Text("Helligkeit \(Int(brightness)) %").font(.system(size: 17, weight: .bold))
            Slider(value: $brightness, in: 10...100, step: 5) { editing in
                // erst beim Loslassen senden
                if !editing { send(UserDefaults.standard.object(forKey: "lastColor") as? Int ?? 4) }
            }
            .tint(Color(red: 0.31, green: 0.70, blue: 1.0))
            Button { send(selected == AmbientColor.off ? AmbientColor.on : AmbientColor.off) } label: {
                Text(selected == AmbientColor.off ? "AN" : "AUS").font(.system(size: 20, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Slant().fill(Color.white.opacity(0.18)))
            }
            Text(message).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            zoneTest
            DisclosureGroup("Protokoll") {
                Text(AmbientStore.check + "\n" + (log.isEmpty ? "Noch nichts gesendet" : log))
                    .font(.caption2.monospaced()).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.footnote).tint(.secondary)
        }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(18)
        .background(Color.black.ignoresSafeArea())
        // Farbe kann auch im Widget geändert worden sein
        .onChange(of: phase) {
            selected = AmbientStore.color
        }
    }

    // Bei M-Farben wandert der Verlauf auch im Bild
    @ViewBuilder private var picture: some View {
        if selected == AmbientColor.effect {
            TimelineView(.periodic(from: .now, by: 0.05)) { context in
                InteriorView(selected: selected,
                             shift: context.date.timeIntervalSinceReferenceDate
                                 .truncatingRemainder(dividingBy: 4) / 4)
            }
        } else {
            InteriorView(selected: selected)
        }
    }

    // M-Farben läuft im Controller; die Nummer lässt sich im Auto durchprobieren
    private var mColors: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("M-Farben").font(.system(size: 17, weight: .bold))
            key("M-Farben starten (Effekt \(mEffect))", active: selected == AmbientColor.effect) {
                send(AmbientColor.effect)
            }
            HStack(spacing: 6) {
                ForEach([-10, -1, 1, 10], id: \.self) { step in
                    key(step > 0 ? "+\(step)" : "\(step)") { play(mEffect + step) }
                }
            }
            HStack(spacing: 6) {
                key("Trans") { play(3) }
                key("Water") { play(39) }
                key("Flow") { play(143) }
            }
        }
        .disabled(busy)
    }

    private func key(_ text: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 14, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Slant().fill(Color.white.opacity(active ? 0.45 : 0.18)))
        }
    }

    private func play(_ number: Int) {
        mEffect = min(max(number, 1), 210)
        send(AmbientColor.effect)
    }

    private var zoneTest: some View {
        DisclosureGroup("Zonen-Test") {
            Text("Erst wird alles blau. Wird danach nur EIN Teil rot, merk dir die Nummer.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(1...12, id: \.self) { number in
                    Button { send(AmbientColor.test + number) } label: {
                        Text("\(number)").font(.headline).frame(maxWidth: .infinity, minHeight: 40)
                            .background(Slant().fill(Color.white.opacity(0.18)))
                    }
                }
            }
        }
        .font(.footnote).tint(.secondary)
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
                        .frame(height: 56)
                }
            }
        }
    }

    private func send(_ color: Int) {
        message = "Sende..."
        busy = true
        Task { @MainActor in
            let ok = await LightController.shared.send(color)
            // die App-Gruppe merkt sich, welche Farbe daraus wirklich wurde
            if ok && (color < AmbientColor.test || color >= AmbientColor.effect) { selected = AmbientStore.color }
            busy = false
            message = ok ? "Gesendet" : "Beleuchtung nicht gefunden"
        }
    }
}
