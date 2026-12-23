/// Hält die schnellen Kerne für Apps und macOS frei: Was im Hintergrund rechnet, stellt sich hinten an, auch was später dazukommt.
public struct Platzmacher: Sendable {
    public private(set) var istAn = false
    /// Wer gerade deswegen hinten steht. Was ein geschicktes startet, zählt mit.
    public private(set) var machenPlatz: [Posten.ID] = []
    private var geschickte: Set<Posten.ID> = []
    private var ausnahmen: Set<Posten.ID> = []

    public init() {}

    public mutating func beginne() { istAn = true }

    /// - Returns: Wer wieder vor darf. Was schon vorher hinten stand, gehört nicht dazu.
    public mutating func beende() -> Set<Posten.ID> {
        defer { self = Platzmacher() }
        return geschickte
    }

    /// Wen der Nutzer selbst vorlässt, der bleibt vorn.
    public mutating func nimmAus(_ ids: Set<Posten.ID>) {
        guard istAn else { return }
        ausnahmen.formUnion(ids)
        geschickte.subtract(ids)
    }

    /// - Returns: Wer jetzt nach hinten soll.
    public mutating func merke(_ stand: Stand) -> [Posten] {
        guard istAn else { return [] }
        let naechste = stand.posten.filter { $0.machtPlatz && !$0.stehtHinten && !ausnahmen.contains($0.id) }
        geschickte.formUnion(naechste.map(\.id))
        machenPlatz = stand.posten.filter { geschickte.contains($0.id) || !geschickte.isDisjoint(with: $0.anordnungen) }.map(\.id)
        return naechste
    }
}

private extension Posten {
    var machtPlatz: Bool {
        guard istAngreifbar, id.programm.istFerngesteuert || id.gruppe == .geister || !id.programm.istApp else { return false }
        // Ohne Projekt sind es meist Dienste für Netz oder Geräte. Die brauchen wenig, und auf sie wartet alles andere.
        return id.gruppe == .rest ? kerne >= 0.5 : kerne >= 0.05 || wollenRechnen > 0
    }
}
