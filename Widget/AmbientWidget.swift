import AppIntents
import SwiftUI
import WidgetKit

// Kleines Widget mit Farbknöpfen, auch für die CarPlay-Widget-Seite
struct AmbientWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BMWAmbi", provider: AmbientProvider()) { entry in
            AmbientView(selected: entry.selected)
                .containerBackground(Color.black, for: .widget)
        }
        .configurationDisplayName("Ambiente")
        .description("Farbe der Ambientebeleuchtung wählen")
        .supportedFamilies([.systemSmall])
    }
}

struct AmbientEntry: TimelineEntry {
    let date: Date
    let selected: Int?
}

struct AmbientProvider: TimelineProvider {
    private var current: AmbientEntry { AmbientEntry(date: .now, selected: AmbientStore.color) }

    func placeholder(in context: Context) -> AmbientEntry { current }
    func getSnapshot(in context: Context, completion: @escaping (AmbientEntry) -> Void) {
        completion(current)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AmbientEntry>) -> Void) {
        completion(Timeline(entries: [current], policy: .never))
    }
}

// Innenraum oben, darunter der Farbstreifen (im Widget geht nur Tippen, kein Schieben)
struct AmbientView: View {
    let selected: Int?

    var body: some View {
        VStack(spacing: 6) {
            InteriorView(selected: selected)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            colorLine
            HStack(spacing: 2) {
                key("−", AmbientColor.dimmer).frame(width: 28)
                key("AN", AmbientColor.on)
                key("AUS", AmbientColor.off)
                key("+", AmbientColor.brighter).frame(width: 28)
            }
        }
    }

    // Dünne Lichtlinie mit Farbverlauf; darüber liegen 8 unsichtbare Tippfelder
    private var colorLine: some View {
        let colors = AmbientColor.strip
        let index = colors.firstIndex { $0.id == selected }
        return ZStack {
            Capsule()
                .fill(LinearGradient(colors: colors.map(\.color),
                                     startPoint: UnitPoint(x: 1.0 / 16, y: 0.5),
                                     endPoint: UnitPoint(x: 15.0 / 16, y: 0.5)))
                .frame(height: 6)
                .shadow(color: index.map { colors[$0].color } ?? .white.opacity(0.4), radius: 5)
            // Punkt auf der gewählten Farbe
            if let index {
                GeometryReader { geo in
                    Circle().fill(colors[index].color)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                        .frame(width: 20, height: 20)
                        .position(x: geo.size.width * (CGFloat(index) + 0.5) / CGFloat(colors.count),
                                  y: geo.size.height / 2)
                }
            }
            HStack(spacing: 0) {
                ForEach(colors) { item in
                    Button(intent: AmbientIntent(color: item.id)) {
                        Color.white.opacity(0.001).frame(maxWidth: .infinity).frame(height: 30)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 30)
    }

    private func key(_ text: String, _ action: Int) -> some View {
        Button(intent: AmbientIntent(color: action)) {
            Text(text).font(.system(size: text.count > 1 ? 11 : 17, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(Slant().fill(Color.white.opacity(0.25)))
        }
        .buttonStyle(.plain)
    }
}
