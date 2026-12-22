import Foundation

/// Meldet einen Stau erst, wenn er eine Minute anhält, und den nächsten erst, wenn dieser ebenso lange vorbei war.
public struct Stauwache: Sendable {
    public private(set) var istStau = false
    private var andersSeit: Date?
    private static let geduld = 60.0

    public init() {}

    /// Was in einer Pause ohne Messung war, zählt nicht mit.
    public mutating func unterbrich() { andersSeit = nil }

    /// Wer jetzt um Vorfahrt bittet, wartet nicht erst eine Minute.
    public mutating func nimmStauAn(_ wartende: Int, kerne: Int) { if wartende > kerne { istStau = true } }

    /// - Returns: `true` genau einmal je Stau.
    public mutating func merke(_ wartende: Int, kerne: Int, um zeit: Date) -> Bool {
        let neu = wartende > (istStau ? kerne : 2 * kerne)
        guard neu != istStau else {
            andersSeit = nil
            return false
        }
        let beginn = andersSeit ?? zeit
        andersSeit = beginn
        guard zeit.timeIntervalSince(beginn) >= Self.geduld else { return false }
        istStau = neu
        andersSeit = nil
        return neu
    }
}
