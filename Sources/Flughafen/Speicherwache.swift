import Foundation

/// Nennt bei knappem Speicher, wer am meisten davon belegt. macOS selbst zählt nicht mit, das kann niemand beenden.
public struct Speicherwache: Sendable {
    public private(set) var fresser: (gruppe: Gruppe, speicherGB: Double)?
    private var knappBis = Date.distantPast
    /// An der Grenze springt die Messung hin und her, die Anzeige soll das nicht.
    private static let nachlauf = 30.0

    public init() {}

    public mutating func merke(_ stand: Stand, um zeit: Date) {
        if stand.speicherIstKnapp { knappBis = zeit.addingTimeInterval(Self.nachlauf) }
        fresser = zeit >= knappBis ? nil : stand.posten.filter { $0.id.gruppe != .macos && $0.id.gruppe != .rest }
            .reduce(into: [Gruppe: Double]()) { $0[$1.id.gruppe, default: 0] += $1.speicherGB }
            .max { $0.value < $1.value }.map { ($0.key, $0.value) }
    }
}
