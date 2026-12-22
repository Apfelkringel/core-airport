import Foundation

/// PIDs werden neu vergeben. Erst mit dem Startzeitpunkt ist sicher, dass noch derselbe Prozess gemeint ist.
public struct Ausweis: Hashable, Sendable {
    public let pid: Int32
    public let start: UInt64

    public init(pid: Int32, start: UInt64) {
        self.pid = pid
        self.start = start
    }
}

public struct Posten: Identifiable, Sendable {
    public struct ID: Hashable, Codable, Sendable {
        public let gruppe: Gruppe
        public let programm: Programm
        public let ort: String?

        public init(gruppe: Gruppe, programm: Programm, ort: String? = nil) {
            self.gruppe = gruppe
            self.programm = programm
            self.ort = ort
        }
    }

    public let id: ID
    public var exemplare = 0
    public var wollenRechnen = 0
    public var kerne = 0.0
    public var speicherGB = 0.0
    /// Kernsekunden seit Mitternacht.
    public var heute = 0.0
    public var seit: Date?
    /// Vom ältesten Prozess, der noch läuft.
    public var ordner: String?
    public var starter: Programm?
    public var eigene: Set<Ausweis> = []
    public var anordnungen: Set<ID> = []

    public var stehtHinten: Bool { !anordnungen.isEmpty }
    public var hatKoffer: Bool { speicherGB / Double(max(1, exemplare)) >= Figur.kofferAb }
    public var istAngreifbar: Bool { id.gruppe != .macos && !eigene.isEmpty }

    public init(_ id: ID) { self.id = id }
}

public enum Mass: CaseIterable, Sendable {
    case kerne, speicher, heute

    public var feld: WritableKeyPath<Posten, Double> {
        switch self {
        case .kerne: \.kerne
        case .speicher: \.speicherGB
        case .heute: \.heute
        }
    }

    /// So genau, wie die Zahl in der Liste steht. Was gleich aussieht, gilt als gleich viel und behält seinen Platz.
    fileprivate func gerundet(_ posten: Posten) -> Double {
        switch self {
        case .kerne where posten.kerne >= 0.05: (posten.kerne * 10).rounded(.toNearestOrEven)
        case .kerne: posten.exemplare == 0 ? 0 : posten.wollenRechnen > 0 ? 0.2 : 0.1
        case .speicher: posten.speicherGB < 0.95 ? (posten.speicherGB * 1024).rounded() / 1024 : (posten.speicherGB * 10).rounded(.toNearestOrEven) / 10
        case .heute: posten.heute < 3600 ? (posten.heute / 60).rounded() : (posten.heute / 360).rounded(.toNearestOrEven) * 6
        }
    }
}

/// Zahlen und Plätze wechseln immer zusammen, alle sechs Sekunden. So passt die Reihenfolge jederzeit zu dem, was dasteht.
public struct Rangliste: Sendable {
    private var gemessen: [Posten.ID: Posten] = [:]
    private var gezeigt: [Posten.ID: Posten] = [:]
    private var reihen: [Mass: [Posten.ID]] = [:]
    /// Sekunden, seit ein Programm zuletzt gerechnet hat oder rechnen wollte.
    private var ruht: [Posten.ID: Double] = [:]
    private var seitUmstellung = 0.0
    private static let geduld = 30.0, umstellung = 6.0

    public init() {}

    /// - Parameter haeltStill: Dann ändert sich nichts. Sonst träfe ein Klick die falsche Zeile.
    public mutating func uebernimm(_ stand: Stand, neuBeginnen: Bool, haeltStill: Bool, nach sekunden: Double = 2) {
        let vorher = neuBeginnen ? [:] : gemessen
        gemessen = Dictionary(uniqueKeysWithValues: stand.posten.map { ($0.id, $0) })
        for id in vorher.keys where gemessen[id] == nil && ruht[id, default: Self.geduld] < Self.geduld { gemessen[id] = Posten(id) }
        ruht = gemessen.mapValues { $0.wollenRechnen > 0 || $0.kerne >= 0.05 ? 0 : ruht[$0.id, default: Self.geduld] + sekunden }
        for id in stand.heute.keys where gemessen[id] == nil { gemessen[id] = Posten(id) }
        gemessen = gemessen.mapValues { neu in
            var glatt = neu
            let alt = vorher[neu.id]?.kerne ?? 0
            if !neuBeginnen { glatt.kerne = alt + (neu.kerne - alt) * gewicht(0.2, nach: sekunden) }
            glatt.heute = stand.heute[neu.id, default: 0]
            return glatt
        }
        seitUmstellung += sekunden
        guard neuBeginnen || (!haeltStill && seitUmstellung >= Self.umstellung) else { return }
        seitUmstellung = 0
        gezeigt = gemessen.mapValues { posten in
            var eintrag = posten
            if posten.exemplare == 0 { eintrag.kerne = 0 }
            return eintrag
        }
        for mass in Mass.allCases { reihen[mass] = geordnet(mass, bisher: neuBeginnen ? [] : reihen[mass, default: []]) }
    }

    public func liste(nach mass: Mass, _ passt: (Gruppe) -> Bool = { _ in true }) -> [Posten] {
        reihen[mass, default: []].filter { passt($0.gruppe) }.map { self[$0] }
    }

    /// Die Zahlen passen zur Reihenfolge. Wen ein Eingriff trifft, ist dagegen immer frisch.
    public subscript(id: Posten.ID) -> Posten {
        var eintrag = gezeigt[id] ?? gemessen[id] ?? Posten(id)
        let frisch = gemessen[id] ?? Posten(id)
        eintrag.eigene = frisch.eigene
        eintrag.anordnungen = frisch.anordnungen
        return eintrag
    }

    private func gehoertDazu(_ posten: Posten, _ mass: Mass) -> Bool {
        if mass != .heute, posten.id.gruppe == .geister, posten.exemplare > 0 { return true }
        return switch mass {
        case .kerne: ruht[posten.id, default: Self.geduld] < Self.geduld
        case .speicher: posten.speicherGB >= 0.05
        case .heute: posten.heute >= 30
        }
    }

    private func geordnet(_ mass: Mass, bisher: [Posten.ID]) -> [Posten.ID] {
        let platz = Dictionary(uniqueKeysWithValues: bisher.enumerated().map { ($1, $0) })
        return gezeigt.values.filter { gehoertDazu($0, mass) }
            .map { (id: $0.id, rang: mass.gerundet($0), platz: platz[$0.id, default: .max], genau: $0[keyPath: mass.feld]) }
            .sorted { ($1.rang, $0.platz, $1.genau) < ($0.rang, $1.platz, $0.genau) }
            .map(\.id)
    }
}
