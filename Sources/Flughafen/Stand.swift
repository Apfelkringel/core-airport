public struct Stand: Sendable {
    public var auslastung: [Double]
    /// So viele Kerne vom ersten an sind langsam und sparsam. Nur auf ihnen rechnet, wer hinten ansteht.
    public var sparkerne: Int
    public var posten: [Posten]
    public var ausgelagertGB: Double
    /// macOS schafft gerade Platz im Speicher. Das bremst alles, auch wenn Kerne frei sind.
    public var speicherIstKnapp: Bool
    public var heute: [Posten.ID: Double]

    public init(auslastung: [Double], sparkerne: Int = 0, posten: [Posten], ausgelagertGB: Double, speicherIstKnapp: Bool = false, heute: [Posten.ID: Double] = [:]) {
        self.auslastung = auslastung
        self.sparkerne = sparkerne
        self.posten = posten
        self.ausgelagertGB = ausgelagertGB
        self.speicherIstKnapp = speicherIstKnapp
        self.heute = heute
    }
}

extension [Posten] {
    var verbrauch: Double { reduce(0) { $0 + $1.kerne } }

    var anstehende: [Programm: Int] {
        reduce(into: [:]) { if $1.wollenRechnen > 0 { $0[$1.id.programm, default: 0] += $1.wollenRechnen } }
    }

    var speicherJeProzess: [Programm: Double] {
        let summen = reduce(into: [Programm: (speicherGB: Double, exemplare: Int)]()) {
            $0[$1.id.programm, default: (0, 0)].speicherGB += $1.speicherGB
            $0[$1.id.programm, default: (0, 0)].exemplare += $1.exemplare
        }
        return summen.mapValues { $0.speicherGB / Double(Swift.max(1, $0.exemplare)) }
    }

    var fleissigstes: Programm? { filter { $0.kerne > 0 || $0.wollenRechnen > 0 }.max { $0.kerne < $1.kerne }?.id.programm }
}
