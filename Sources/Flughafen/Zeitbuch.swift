public struct Rechenzeit: Sendable {
    public let elternPID: Int
    public let eigene: Double
    public let kinder: Double?
    /// Beendet, aber vom Elternprozess noch nicht abgeholt. macOS meldet dann keine Zeiten mehr.
    public let istBeendet: Bool

    public init(elternPID: Int, eigene: Double, kinder: Double?, istBeendet: Bool = false) {
        self.elternPID = elternPID
        self.eigene = eigene
        self.kinder = kinder
        self.istBeendet = istBeendet
    }
}

/// Endet ein Kind, schreibt macOS dem Elternprozess dessen ganze Rechenzeit gut, oft Stunden. Was davon schon gezählt war, wird hier abgezogen.
public struct Zeitbuch: Sendable {
    private var bekannt: [Int: Rechenzeit] = [:]
    private var ausstehend: [Int: Double] = [:]

    public init() {}

    /// Die Zeiten der Kinder müssen vor denen der Prozesse gelesen sein. Sonst wird ein Kind gutgeschrieben, das noch als lebend gilt.
    public mutating func verbrauch(bis messung: [Int: Rechenzeit]) -> [Int: Double] {
        let alt = bekannt
        let neu = messung.reduce(into: messung) { neu, eintrag in
            guard eintrag.value.istBeendet else { return }
            let zuletzt = alt[eintrag.key]
            neu[eintrag.key] = Rechenzeit(elternPID: eintrag.value.elternPID, eigene: zuletzt?.eigene ?? 0, kinder: zuletzt?.kinder, istBeendet: true)
        }
        /// Eine kleinere Zeit gehört zu einem neuen Prozess mit derselben PID.
        func lebtNoch(_ pid: Int) -> Bool { neu[pid].map { $0.eigene >= alt[pid]?.eigene ?? 0 } ?? false }

        var gezaehlt: [Int: Double] = [:]
        for (pid, zeit) in alt where !lebtNoch(pid) {
            var ahn = zeit.elternPID
            // Wiederverwendete PIDs können einen Kreis bilden, deshalb die Grenze.
            for _ in 0..<40 where !lebtNoch(ahn) { ahn = alt[ahn]?.elternPID ?? ahn }
            // Ist die Zeit der Kinder unbekannt, lässt sich nichts abziehen. Dann zählt die Gutschrift gar nicht.
            gezaehlt[ahn, default: 0] += zeit.eigene + (zeit.kinder ?? .infinity)
        }

        var verbrauch: [Int: Double] = [:], offen: [Int: Double] = [:]
        for (pid, zeit) in neu {
            guard let vorher = alt[pid], lebtNoch(pid) else {
                verbrauch[pid] = zeit.eigene
                continue
            }
            var kurzlaeufer = 0.0
            if let kinder = zeit.kinder, let frueher = vorher.kinder {
                let gutschrift = max(0, kinder - frueher), abzug = gezaehlt[pid, default: 0] + ausstehend[pid, default: 0]
                kurzlaeufer = max(0, gutschrift - abzug)
                // Verfällt nach einer Messung: Nicht jeder Elternprozess holt seine Kinder ab.
                offen[pid] = min(gezaehlt[pid, default: 0], max(0, abzug - gutschrift))
            }
            verbrauch[pid] = zeit.eigene - vorher.eigene + kurzlaeufer
        }
        bekannt = neu
        ausstehend = offen
        return verbrauch
    }
}
