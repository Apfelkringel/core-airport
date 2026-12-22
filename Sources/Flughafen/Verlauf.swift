import Foundation

/// Misst die App seltener, zählt jede Messung entsprechend mehr. `jeMessung` gilt für den üblichen Abstand von zwei Sekunden.
func gewicht(_ jeMessung: Double, nach sekunden: Double) -> Double { 1 - pow(1 - jeMessung, sekunden / 2) }

public struct Verlauf: Sendable {
    public struct Punkt: Sendable {
        public let zeit: Date
        public let bahnen: [(gruppe: Gruppe?, wartende: Int)]

        public var summe: Int { bahnen.reduce(0) { $0 + $1.wartende } }
    }

    public static let dauer = 600.0
    /// Liegt mehr dazwischen, wurde nicht gemessen. Dann bleibt eine Lücke statt einer erfundenen Linie.
    public static let laengsterAbstand = 20.0

    public private(set) var punkte: [Punkt] = []

    public init() {}

    public mutating func merke(_ bahnen: [(gruppe: Gruppe?, wartende: Int)], um zeit: Date) {
        punkte.removeAll { zeit.timeIntervalSince($0.zeit) > Self.dauer || $0.zeit > zeit }
        punkte.append(Punkt(zeit: zeit, bahnen: bahnen))
    }

    public var abschnitte: [ArraySlice<Punkt>] {
        var grenzen = [0]
        grenzen += punkte.indices.dropFirst().filter { punkte[$0].zeit.timeIntervalSince(punkte[$0 - 1].zeit) > Self.laengsterAbstand }
        return zip(grenzen, grenzen.dropFirst() + [punkte.count]).map { punkte[$0..<$1] }.filter { !$0.isEmpty }
    }
}
