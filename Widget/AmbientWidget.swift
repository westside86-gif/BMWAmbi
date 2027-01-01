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
            HStack(spacing: 0) {
                ForEach(AmbientColor.strip) { item in
                    Button(intent: AmbientIntent(color: item.id)) {
                        Rectangle().fill(item.color)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .overlay(Rectangle().stroke(Color.black, lineWidth: selected == item.id ? 3 : 0))
                    }
                    .buttonStyle(.plain)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            Button(intent: AmbientIntent(color: AmbientColor.off)) {
                Text("AUS").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .background(Slant().fill(Color.white.opacity(0.25)))
            }
            .buttonStyle(.plain)
        }
    }
}
