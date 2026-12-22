import Foundation

/// Die letzten 24 Stunden in Abschnitten zu zehn Minuten: wie viele rechnen wollten und wer davon am meisten.
public struct Tagesverlauf: Codable, Sendable {
    public struct Abschnitt: Codable, Sendable {
        public let beginn: Date
        private var gemessen = 0.0
        private var wartezeit: [Gruppe: Double] = [:]

        fileprivate init(beginn: Date) { self.beginn = beginn }

        fileprivate mutating func zaehle(_ posten: [Posten], ueber sekunden: Double) {
            gemessen += sekunden
            for eintrag in posten where eintrag.wollenRechnen > 0 { wartezeit[eintrag.id.gruppe, default: 0] += Double(eintrag.wollenRechnen) * sekunden }
        }

        /// Im Mittel über die gemessene Zeit.
        public var wartende: Double { gemessen > 0 ? wartezeit.values.reduce(0, +) / gemessen : 0 }
        public var spitze: (gruppe: Gruppe, wartende: Double)? {
            wartezeit.max { ($0.value, $1.key.name) < ($1.value, $0.key.name) }.map { ($0.key, $0.value / gemessen) }
        }
    }

    public static let dauer = 86_400.0, laenge = 600.0

    public private(set) var abschnitte: [Abschnitt] = []

    public init() {}

    public mutating func merke(_ posten: [Posten], um zeit: Date, nach sekunden: Double) {
        let beginn = Date(timeIntervalSinceReferenceDate: (zeit.timeIntervalSinceReferenceDate / Self.laenge).rounded(.down) * Self.laenge)
        abschnitte.removeAll { zeit.timeIntervalSince($0.beginn) > Self.dauer || $0.beginn > beginn }
        if abschnitte.last?.beginn != beginn { abschnitte.append(Abschnitt(beginn: beginn)) }
        // Nach einer Pause zählt nur, was wirklich gemessen ist.
        abschnitte[abschnitte.count - 1].zaehle(posten, ueber: min(sekunden, Verlauf.laengsterAbstand))
    }
}
