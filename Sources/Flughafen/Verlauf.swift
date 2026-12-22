import Foundation

/// Misst die App seltener, zählt jede Messung entsprechend mehr. `jeMessung` gilt für den üblichen Abstand von zwei Sekunden.
func gewicht(_ jeMessung: Double, nach sekunden: Double) -> Double { 1 - pow(1 - jeMessung, sekunden / 2) }

public struct Verlauf: Codable, Sendable {
    public struct Bahn: Codable, Sendable {
        public let gruppe: Gruppe?
        public let wartende: Int
    }

    public struct Punkt: Codable, Sendable {
        public let zeit: Date
        public let bahnen: [Bahn]

        public var summe: Int { bahnen.reduce(0) { $0 + $1.wartende } }
    }

    public static let dauer = 600.0
    /// Liegt mehr dazwischen, wurde nicht gemessen. Dann bleibt eine Lücke statt einer erfundenen Linie.
    public static let laengsterAbstand = 20.0

    public private(set) var punkte: [Punkt] = []

    public init() {}

    public init(from quelle: Decoder) throws {
        // Eine Fassung mit anderer Bahnenzahl könnte ihn geschrieben haben.
        punkte = try quelle.container(keyedBy: CodingKeys.self).decode([Punkt].self, forKey: .punkte).filter { $0.bahnen.count == Hallenplan.bahnen }
    }

    public mutating func merke(_ bahnen: [(gruppe: Gruppe?, wartende: Int)], um zeit: Date) {
        punkte.removeAll { zeit.timeIntervalSince($0.zeit) > Self.dauer || $0.zeit > zeit }
        punkte.append(Punkt(zeit: zeit, bahnen: bahnen.map(Bahn.init)))
    }

    public var abschnitte: [ArraySlice<Punkt>] {
        var grenzen = [0]
        grenzen += punkte.indices.dropFirst().filter { punkte[$0].zeit.timeIntervalSince(punkte[$0 - 1].zeit) > Self.laengsterAbstand }
        return zip(grenzen, grenzen.dropFirst() + [punkte.count]).map { punkte[$0..<$1] }.filter { !$0.isEmpty }
    }
}
