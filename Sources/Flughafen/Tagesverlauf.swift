import Foundation

/// Die letzten 24 Stunden in Abschnitten zu zehn Minuten: wie viele rechnen wollten und wer davon am meisten.
public struct Tagesverlauf: Codable, Sendable {
    public struct Abschnitt: Codable, Sendable {
        public let beginn: Date
        private var gemessen = 0.0
        private var wartezeit: [Gruppe: Double] = [:]
        /// Fehlt in Abschnitten, die eine Fassung vor 3.6 gesichert hat.
        private var programme: [Posten.ID: Double]? = [:]

        fileprivate init(beginn: Date) { self.beginn = beginn }

        fileprivate mutating func zaehle(_ posten: [Posten], ueber sekunden: Double) {
            gemessen += sekunden
            for eintrag in posten where eintrag.wollenRechnen > 0 {
                wartezeit[eintrag.id.gruppe, default: 0] += Double(eintrag.wollenRechnen) * sekunden
                programme?[eintrag.id, default: 0] += Double(eintrag.wollenRechnen) * sekunden
            }
        }

        /// Ein ganzer Tag wird jede Minute gesichert, deshalb bleiben von einem fertigen Abschnitt nur die Vordersten.
        fileprivate mutating func schliesse() {
            programme = programme.map { Dictionary(uniqueKeysWithValues: $0.sorted { $0.value > $1.value }.prefix(Tagesverlauf.behalten).map { ($0.key, $0.value) }) }
        }

        public var kenntProgramme: Bool { programme?.isEmpty == false }

        /// Der Größe nach, so genau, wie die Zahl in der Liste steht.
        public var anstehende: [(id: Posten.ID, wartende: Double)] {
            (programme ?? [:]).map { (id: $0.key, wartende: ($0.value / gemessen * 10).rounded() / 10) }
                .filter { $0.wartende > 0 }
                .sorted { ($0.wartende, $1.id.programm.name, $1.id.ort ?? "") > ($1.wartende, $0.id.programm.name, $0.id.ort ?? "") }
        }

        /// Im Mittel über die gemessene Zeit.
        public var wartende: Double { gemessen > 0 ? wartezeit.values.reduce(0, +) / gemessen : 0 }
        public var spitze: (gruppe: Gruppe, wartende: Double)? {
            wartezeit.max { ($0.value, $1.key.name) < ($1.value, $0.key.name) }.map { ($0.key, $0.value / gemessen) }
        }
    }

    public static let dauer = 86_400.0, laenge = 600.0
    static let behalten = 15

    public private(set) var abschnitte: [Abschnitt] = []

    public init() {}

    public mutating func merke(_ posten: [Posten], um zeit: Date, nach sekunden: Double) {
        let beginn = Date(timeIntervalSinceReferenceDate: (zeit.timeIntervalSinceReferenceDate / Self.laenge).rounded(.down) * Self.laenge)
        abschnitte.removeAll { zeit.timeIntervalSince($0.beginn) > Self.dauer || $0.beginn > beginn }
        if abschnitte.last?.beginn != beginn {
            if !abschnitte.isEmpty { abschnitte[abschnitte.count - 1].schliesse() }
            abschnitte.append(Abschnitt(beginn: beginn))
        }
        // Nach einer Pause zählt nur, was wirklich gemessen ist.
        abschnitte[abschnitte.count - 1].zaehle(posten, ueber: min(sekunden, Verlauf.laengsterAbstand))
    }
}
