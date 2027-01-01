import AppIntents
import CoreBluetooth
import SwiftUI
import WidgetKit

// Ambientebeleuchtung (LED-LAMP-Steuergerät LEDCAR-01, Dienst FFE0, Kanal FFE1)
struct AmbientColor: Identifiable {
    let id: Int
    let r, g, b: UInt8
    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }

    static let all = [
        AmbientColor(id: 0, r: 255, g: 90, b: 0),     // Orange
        AmbientColor(id: 1, r: 255, g: 0, b: 0),      // Rot
        AmbientColor(id: 2, r: 0, g: 140, b: 255),    // Hellblau
        AmbientColor(id: 3, r: 0, g: 0, b: 255),      // Blau
        AmbientColor(id: 4, r: 255, g: 255, b: 255),  // Weiß
        AmbientColor(id: 5, r: 150, g: 0, b: 255),    // Lila
        AmbientColor(id: 7, r: 255, g: 200, b: 0),    // Gelb
        AmbientColor(id: 8, r: 0, g: 255, b: 0)       // Grün
    ]
    // Reihenfolge im Farbstreifen des Widgets
    static var strip: [AmbientColor] {
        [1, 0, 7, 8, 2, 3, 5, 4].compactMap { id in all.first { $0.id == id } }
    }
    static let off = 6
    static let dimmer = 100     // Knopf "−" im Widget
    static let brighter = 101   // Knopf "+" im Widget
    static let on = 102         // wieder an, mit der letzten Farbe
    static let effect = 300     // 300 M-Farben, 301 Regenbogen, 302 Atmen
    static let test = 200       // 201...212: Zonen-Test
}

// Zuletzt gesendete Farbe, für App und Widget gemeinsam (über eine App-Gruppe)
enum AmbientStore {
    // Sideloadly benennt die Gruppe um, deshalb den echten Namen aus dem Profil lesen
    static var group: String {
        profileGroups.first { $0.contains("bmwambi") } ?? "group.de.andre.bmwambi"
    }

    // Für die Fehlersuche: kann die App den gemeinsamen Speicher benutzen?
    static var check: String {
        let usable = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil
        let list = profileGroups.isEmpty ? "keine" : profileGroups.joined(separator: ", ")
        return "Gemeinsamer Speicher: \(usable ? "ja" : "nein")\nGruppen im Profil: \(list)"
    }

    private static var profileGroups: [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound ..< end.upperBound), format: nil) as? [String: Any],
              let rights = plist["Entitlements"] as? [String: Any],
              let groups = rights["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
    static var color: Int? {
        get { defaults.object(forKey: "color") as? Int }
        set { defaults.set(newValue, forKey: "color") }
    }
}

// Leuchtender Strich in der gewählten Farbe
struct GlowLine: View {
    let selected: Int?

    var body: some View {
        let chosen = AmbientColor.all.first { $0.id == selected }
        let colors: [Color] = chosen.map { [$0.color, $0.color] }
            ?? (selected == AmbientColor.off ? [Color(white: 0.25), Color(white: 0.25)]
                                             : AmbientColor.all.map(\.color))
        let glow = chosen?.color ?? .clear
        Capsule()
            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            .frame(height: 6)
            .shadow(color: glow, radius: 4)
            .shadow(color: glow, radius: 10)
            .padding(.horizontal, 4)
    }
}

struct Slant: Shape {
    func path(in r: CGRect) -> Path {
        let lean = min(r.height * 0.3, 10)
        var p = Path()
        p.addLines([CGPoint(x: r.minX + lean, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                    CGPoint(x: r.maxX - lean, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        p.closeSubpath()
        return p
    }
}

// Innenraum des E92; die Lichtebene wird in der gewählten Farbe darübergelegt
struct InteriorView: View {
    let selected: Int?
    var override: Color? = nil

    var body: some View {
        if let photo = UIImage(named: "innenraum.jpg") {
            Image(uiImage: photo).resizable().scaledToFit()
                .overlay { light }
                .compositingGroup()
        }
    }

    @ViewBuilder private var light: some View {
        if let shown = override ?? AmbientColor.all.first(where: { $0.id == selected })?.color,
           let layer = UIImage(named: "licht.png") {
            Image(uiImage: layer).renderingMode(.template).resizable()
                .foregroundStyle(shown)
                .blendMode(.plusLighter)
        }
    }
}

// Eigene Effekte: Farbe zum Zeitpunkt t, die Farben verlaufen ineinander
enum LightEffect {
    static let names = ["M-Farben", "Regenbogen", "Atmen"]

    static func rgb(_ number: Int, _ t: Double) -> (Double, Double, Double) {
        switch number {
        case 0: return blend([(0, 150, 255), (20, 0, 255), (255, 0, 0)], t / 3)
        case 1: return blend([(255, 0, 0), (255, 160, 0), (0, 255, 0), (0, 200, 255), (0, 0, 255), (180, 0, 255)], t / 2.5)
        default:
            let last = UserDefaults.standard.object(forKey: "lastColor") as? Int ?? 4
            let c = AmbientColor.all.first { $0.id == last }
            let level: Double = 0.1 + 0.9 * (1 - cos(t * 2 * Double.pi / 5)) / 2
            return (Double(c?.r ?? 255) * level, Double(c?.g ?? 255) * level, Double(c?.b ?? 255) * level)
        }
    }

    private static func blend(_ list: [(Double, Double, Double)], _ position: Double) -> (Double, Double, Double) {
        let i = Int(position) % list.count
        let f: Double = position - position.rounded(.down)
        let a = list[i], b = list[(i + 1) % list.count]
        return (a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f)
    }

    static func color(_ number: Int, _ date: Date) -> Color {
        let v = rgb(number, date.timeIntervalSinceReferenceDate)
        return Color(red: v.0 / 255, green: v.1 / 255, blue: v.2 / 255)
    }
}

// Läuft im Prozess der App, auch wenn der Knopf im Widget gedrückt wird
struct AmbientIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Ambientefarbe"

    @Parameter(title: "Farbe") var color: Int

    init() {}
    init(color: Int) { self.color = color }

    func perform() async throws -> some IntentResult {
        _ = await LightController.shared.send(color)
        return .result()
    }
}

// Verbinden, Befehl senden, wieder trennen
final class LightController: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = LightController()

    private let queue = DispatchQueue(label: "de.andre.bmwambi.light")
    private let service = CBUUID(string: "FFE0")
    private let channel = CBUUID(string: "FFE1")
    private let key = "ambientDevice"
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var frames: [[UInt8]] = []
    private var done: ((Bool) -> Void)?
    private var attempt = 0
    private var selected = 0

    private var timer: DispatchSourceTimer?

    // Effekt beenden und Verbindung lösen
    func stopEffect() {
        queue.async { self.endEffect() }
    }

    private func endEffect() {
        guard timer != nil else { return }
        timer?.cancel()
        timer = nil
        if central?.state == .poweredOn, let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
    }

    // Solange verbunden bleiben und etwa 8-mal pro Sekunde die nächste Farbe senden
    private func run(_ number: Int, _ p: CBPeripheral, _ target: CBCharacteristic) {
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: 0.12)
        source.setEventHandler {
            let v = LightEffect.rgb(number, Date().timeIntervalSinceReferenceDate)
            let level = min(max(UserDefaults.standard.object(forKey: "brightness") as? Double ?? 100, 10), 100) / 100
            let r = UInt8(v.0 * level), g = UInt8(v.1 * level), b = UInt8(v.2 * level)
            let list: [[UInt8]] = [[0x7B, 0xFF, 0x07, r, g, b, 0x00, 0xFF, 0xBF],
                                   [0x7E, 0xFF, 0x05, 0x03, r, g, b, 0xFF, 0xEF],
                                   [0x7E, 0x00, 0x05, 0x03, r, g, b, 0x00, 0xEF]]
            for frame in list { p.writeValue(Data(frame), for: target, type: .withoutResponse) }
        }
        timer = source
        source.resume()
        let completion = done
        done = nil
        completion?(true)
    }

    func send(_ color: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { self.begin(color) { continuation.resume(returning: $0) } }
        }
    }

    // Das Steuergerät kennt je nach Ausgang den 7B- oder den 7E-Rahmen, deshalb beide
    // Zonen-Test (geraten): erst alles blau, dann Rot mit einer Zonen-Nummer an einer freien Stelle
    private func testCommands(_ number: Int) -> [[UInt8]] {
        var list = commands(2)
        let zone = UInt8((number - 1) % 4 + 1)
        switch (number - 1) / 4 {
        case 0: list.append([0x7B, 0xFF, 0x07, 0xFF, 0x00, 0x00, 0x00, zone, 0xBF])
        case 1: list.append([0x7B, 0xFF, 0x07, 0xFF, 0x00, 0x00, zone, 0xFF, 0xBF])
        default: list.append([0x7E, 0xFF, 0x05, 0x03, 0xFF, 0x00, 0x00, zone, 0xEF])
        }
        return list
    }

    private func commands(_ index: Int) -> [[UInt8]] {
        let c = AmbientColor.all.first { $0.id == index }
        // Helligkeit: die Farbwerte kleiner rechnen
        let level = UserDefaults.standard.object(forKey: "brightness") as? Double ?? 100
        let dim = { (v: UInt8) -> UInt8 in UInt8(Double(v) * min(max(level, 10), 100) / 100) }
        let (r, g, b) = (dim(c?.r ?? 0), dim(c?.g ?? 0), dim(c?.b ?? 0))
        // Anmeldung direkt nach dem Verbinden, sonst ignoriert das Steuergerät die Befehle
        var list: [[UInt8]] = [[0x2A, 0x02, 0xA1, 0x23, 0x45, 0x67, 0x56, 0x02, 0xAF]]
        if c != nil {   // einschalten
            list.append([0x7B, 0xFF, 0x04, 0x03, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF])
            list.append([0x7E, 0xFF, 0x04, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xEF])
        }
        // Aus = Farbe Schwarz
        list.append([0x7B, 0xFF, 0x07, r, g, b, 0x00, 0xFF, 0xBF])
        list.append([0x7E, 0xFF, 0x05, 0x03, r, g, b, 0xFF, 0xEF])
        list.append([0x7E, 0x00, 0x05, 0x03, r, g, b, 0x00, 0xEF])
        return list
    }

    private func begin(_ request: Int, completion: @escaping (Bool) -> Void) {
        guard done == nil else { return completion(false) }
        if timer != nil {   // erst den laufenden Effekt beenden, dann neu verbinden
            endEffect()
            queue.asyncAfter(deadline: .now() + 0.6) { self.begin(request, completion: completion) }
            return
        }
        var color = request
        let store = UserDefaults.standard
        if request == AmbientColor.dimmer || request == AmbientColor.brighter {
            let level = store.object(forKey: "brightness") as? Double ?? 100
            let step: Double = request == AmbientColor.brighter ? 25 : -25
            store.set(min(max(level + step, 25), 100), forKey: "brightness")
            color = store.object(forKey: "lastColor") as? Int ?? 4
        }
        if request == AmbientColor.on { color = store.object(forKey: "lastColor") as? Int ?? 4 }
        if color != AmbientColor.off && color < AmbientColor.test { store.set(color, forKey: "lastColor") }
        if color >= AmbientColor.effect {
            // Anmelden und einschalten, die Farben schickt danach der Effekt
            frames = Array(commands(4).prefix(3))
        } else if color > AmbientColor.test {
            frames = testCommands(color - AmbientColor.test)
        } else {
            frames = commands(color)
        }
        UserDefaults.standard.removeObject(forKey: "ambientLog")
        note("Start, Farbe \(color)")
        selected = color
        done = completion
        attempt += 1
        let current = attempt
        queue.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.attempt == current, self.done != nil else { return }
            self.note("Zeit abgelaufen, Bluetooth-Status \(self.central?.state.rawValue ?? -1)")
            // gemerktes Gerät nicht erreichbar: beim nächsten Mal neu suchen
            UserDefaults.standard.removeObject(forKey: self.key)
            self.finish(false)
        }
        if let central {
            if central.state == .poweredOn { connect(central) }
        } else {
            central = CBCentralManager(delegate: self, queue: queue)
        }
    }

    private func connect(_ central: CBCentralManager) {
        if let text = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: text),
           let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            note("Gemerktes Gerät, verbinde")
            peripheral = known
            known.delegate = self
            central.connect(known)
        } else {
            note("Suche Steuergerät")
            central.scanForPeripherals(withServices: [service])
        }
    }

    // Protokoll für die Fehlersuche, in der App unter "Protokoll"
    private func note(_ text: String) {
        let old = UserDefaults.standard.string(forKey: "ambientLog") ?? ""
        UserDefaults.standard.set(old + text + "\n", forKey: "ambientLog")
    }

    private func finish(_ ok: Bool) {
        guard let completion = done else { return }
        done = nil
        if central?.state == .poweredOn {
            central?.stopScan()
            if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        }
        peripheral = nil
        completion(ok)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard done != nil else { return }
        if central.state == .poweredOn {
            connect(central)
        } else if central.state != .unknown && central.state != .resetting {
            finish(false)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        guard name.uppercased().hasPrefix("LEDCAR") else { return }
        note("Gefunden: \(name)")
        central.stopScan()
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        note("Verbunden")
        p.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        note("Verbinden fehlgeschlagen: \(error?.localizedDescription ?? "?")")
        finish(false)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        note("Dienste: " + (p.services ?? []).map(\.uuid.uuidString).joined(separator: ", "))
        guard let found = p.services?.first(where: { $0.uuid == service }) else { return finish(false) }
        p.discoverCharacteristics(nil, for: found)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let target = s.characteristics?.first(where: { $0.uuid == channel }) else { return finish(false) }
        note("Kanäle: " + (s.characteristics ?? []).map(\.uuid.uuidString).joined(separator: ", "))
        let list = frames
        let current = attempt
        let pause: Double = selected > AmbientColor.test && selected < AmbientColor.effect ? 1.5 : 0
        for (i, frame) in list.enumerated() {
            var delay: Double = 0.12 * Double(i)
            if i > 0 { delay += 0.2 }
            if i == list.count - 1 { delay += pause }
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard self?.attempt == current, self?.done != nil else { return }
                p.writeValue(Data(frame), for: target, type: .withoutResponse)
            }
        }
        queue.asyncAfter(deadline: .now() + 0.12 * Double(list.count) + 0.5 + pause) { [weak self] in
            guard let self, self.attempt == current, self.done != nil else { return }
            UserDefaults.standard.set(p.identifier.uuidString, forKey: self.key)
            self.note("\(list.count) Befehle gesendet")
            if self.selected < AmbientColor.test {
                AmbientStore.color = self.selected
                WidgetCenter.shared.reloadAllTimelines()
            }
            if self.selected >= AmbientColor.effect {
                self.run(self.selected - AmbientColor.effect, p, target)
            } else {
                self.finish(true)
            }
        }
    }
}
