public enum Gruppe: Hashable, Codable, Sendable {
    case geister
    case vorhaben(String)
    case app(String)
    /// Das Betriebssystem, auch unter Linux. Der Name steht so in gespeicherten Verläufen.
    case macos
    case rest

    public var name: String {
        switch self {
        case .geister: wort(de: "Geisterbrowser", en: "Ghost browsers")
        case .vorhaben(let name), .app(let name): name
        case .macos: System.name
        case .rest: wort(de: "Alles andere", en: "Everything else")
        }
    }
}

struct Belegung {
    static let macos = Hallenplan.bahnen - 2
    static let rest = Hallenplan.bahnen - 1
    private static let geister = 0
    private static let anspruchBeimWarten = 0.1
    private static let vergabe = Array(1..<macos) + [geister]

    private(set) var plaetze: [Gruppe?] = Array(repeating: nil, count: macos) + [.macos, .rest]
    private var bedarf: [Gruppe: Double] = [:]

    init() {}

    init(wie bahnen: [Gruppe?]) {
        for platz in Self.vergabe where platz < bahnen.count { plaetze[platz] = bahnen[platz] }
    }

    /// Wer noch rechnet, behält auch bei einem Neubeginn seine Bahn und damit seine Farbe.
    mutating func uebernimm(_ stand: Stand, neuBeginnen: Bool, nach sekunden: Double) {
        if neuBeginnen { bedarf = [:] }
        // Bei voller Last kommt mancher kaum zum Rechnen, gerade weil er ansteht. Auch der braucht eine Bahn.
        let verbrauch = stand.posten.reduce(into: [Gruppe: Double]()) { $0[$1.id.gruppe, default: 0] += $1.kerne + Double($1.wollenRechnen) * Self.anspruchBeimWarten }
        for gruppe in Set(bedarf.keys).union(verbrauch.keys) where gruppe != .macos && gruppe != .rest && gruppe != .geister {
            let alt = bedarf[gruppe, default: 0], neu = verbrauch[gruppe, default: 0]
            let wert = neuBeginnen ? neu : alt + (neu - alt) * gewicht(0.15, nach: sekunden)
            bedarf[gruppe] = wert < 0.03 ? nil : wert
        }

        let spuktEs = stand.posten.contains { $0.id.gruppe == .geister }
        if spuktEs { plaetze[Self.geister] = .geister } else if plaetze[Self.geister] == .geister { plaetze[Self.geister] = nil }
        for platz in Self.vergabe {
            if let gruppe = plaetze[platz], gruppe != .geister, bedarf[gruppe] == nil { plaetze[platz] = nil }
        }
        let wartende = bedarf.filter { !plaetze.contains($0.key) && $0.value >= 0.15 }.sorted { ($0.value, $1.key.name) > ($1.value, $0.key.name) }
        for (gruppe, wert) in wartende {
            let offene = Self.vergabe.filter { plaetze[$0] != .geister }
            if let frei = offene.first(where: { plaetze[$0] == nil }) {
                plaetze[frei] = gruppe
            } else if let schwaechster = offene.min(by: { anspruch($0) < anspruch($1) }), wert > anspruch(schwaechster) * 1.5 + 0.2 {
                plaetze[schwaechster] = gruppe
            }
        }
    }

    private func anspruch(_ platz: Int) -> Double { plaetze[platz].flatMap { bedarf[$0] } ?? 0 }
}
