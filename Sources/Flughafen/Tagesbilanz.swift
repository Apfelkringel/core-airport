import Foundation

/// Kernsekunden je Programm und Vorhaben seit Mitternacht. Gezählt wird nur, solange die App läuft.
public struct Tagesbilanz: Codable, Sendable {
    private let tag: Date
    public private(set) var kernsekunden: [Posten.ID: Double] = [:]

    public init(um zeit: Date) { tag = Calendar.current.startOfDay(for: zeit) }

    public mutating func zaehle(_ posten: some Sequence<Posten>, ueber sekunden: Double, um zeit: Date) {
        if Calendar.current.startOfDay(for: zeit) != tag { self = Tagesbilanz(um: zeit) }
        for eintrag in posten where eintrag.kerne > 0 { kernsekunden[eintrag.id, default: 0] += eintrag.kerne * sekunden }
    }
}
