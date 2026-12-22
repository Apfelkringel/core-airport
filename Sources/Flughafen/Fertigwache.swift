import Foundation

/// Sagt Bescheid, wenn ein Programm mit seiner Arbeit durch ist. Kurze Lücken zählen nicht: Ein Bau startet ständig neue Prozesse.
public struct Fertigwache: Sendable {
    public struct Fertig: Sendable {
        public let id: Posten.ID
        public let dauer: TimeInterval?
    }

    private var erwartete: [Posten.ID: (beginn: Date?, wegSeit: Date?)] = [:]
    private static let geduld = 10.0

    public init() {}

    public var istLeer: Bool { erwartete.isEmpty }
    public func erwartet(_ id: Posten.ID) -> Bool { erwartete[id] != nil }
    public mutating func erwarte(_ posten: Posten) { erwartete[posten.id] = (posten.seit, nil) }
    public mutating func vergiss(_ id: Posten.ID) { erwartete[id] = nil }

    /// - Returns: Wer seit der letzten Messung als fertig gilt, jeder genau einmal.
    public mutating func merke(_ laufende: Set<Posten.ID>, um zeit: Date) -> [Fertig] {
        var fertige: [Fertig] = []
        for (id, eintrag) in erwartete {
            let wegSeit = laufende.contains(id) ? nil : eintrag.wegSeit ?? zeit
            erwartete[id]?.wegSeit = wegSeit
            guard let wegSeit, zeit.timeIntervalSince(wegSeit) >= Self.geduld else { continue }
            erwartete[id] = nil
            fertige.append(Fertig(id: id, dauer: eintrag.beginn.map(wegSeit.timeIntervalSince)))
        }
        return fertige
    }
}
