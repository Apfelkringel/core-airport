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

    /// Um mindestens so viel muss eine Zeile vorn liegen, bevor sie eine andere überholt.
    fileprivate var vorsprung: Double { self == .heute ? 60 : 0.1 }
}

/// Zahlen sind immer frisch, Plätze ruhig: Umgestellt wird nur alle zehn Sekunden, nach dem Schnitt der letzten Zeit und nur bei deutlichem Vorsprung.
public struct Rangliste: Sendable {
    private var posten: [Posten.ID: Posten] = [:]
    private var heute: [Posten.ID: Double] = [:]
    private var reihen: [Mass: [Posten.ID]] = [:]
    private var kerneImSchnitt: [Posten.ID: Double] = [:]
    /// Sekunden, seit ein Programm zuletzt gerechnet hat oder rechnen wollte.
    private var ruht: [Posten.ID: Double] = [:]
    private var seitUmstellung = 0.0
    private static let geduld = 30.0, umstellung = 10.0

    public init() {}

    /// - Parameter haeltStill: Solange der Zeiger auf der Liste ist, kommt, geht und wechselt keine Zeile. Sonst träfe ein Klick die falsche.
    public mutating func uebernimm(_ stand: Stand, neuBeginnen: Bool, haeltStill: Bool, nach sekunden: Double = 2) {
        let vorher = neuBeginnen ? [:] : posten
        heute = stand.heute
        posten = Dictionary(uniqueKeysWithValues: stand.posten.map { ($0.id, $0) })
        for id in vorher.keys where posten[id] == nil && (haeltStill || ruht[id, default: Self.geduld] < Self.geduld) { posten[id] = Posten(id) }
        kerneImSchnitt = posten.mapValues { neu in
            let alt = kerneImSchnitt[neu.id, default: 0]
            return neuBeginnen ? neu.kerne : alt + (neu.kerne - alt) * gewicht(0.12, nach: sekunden)
        }
        if !neuBeginnen {
            posten = posten.mapValues { neu in
                var glatt = neu
                let alt = vorher[neu.id]?.kerne ?? 0
                glatt.kerne = alt + (neu.kerne - alt) * gewicht(0.3, nach: sekunden)
                return glatt
            }
        }
        ruht = posten.mapValues { $0.wollenRechnen > 0 || $0.kerne >= 0.05 ? 0 : ruht[$0.id, default: Self.geduld] + sekunden }
        seitUmstellung += sekunden
        guard neuBeginnen || !haeltStill else { return }
        let stelltUm = neuBeginnen || seitUmstellung >= Self.umstellung
        if stelltUm { seitUmstellung = 0 }
        for mass in Mass.allCases {
            let bisher = neuBeginnen ? [] : reihen[mass, default: []]
            reihen[mass] = stelltUm ? umgestellt(bisher + neue(mass, neben: bisher), mass) : bisher + neue(mass, neben: bisher)
        }
    }

    public func liste(nach mass: Mass, _ passt: (Gruppe) -> Bool = { _ in true }) -> [Posten] {
        reihen[mass, default: []].filter { passt($0.gruppe) }.map { self[$0] }
    }

    /// Was heute gerechnet hat, steht auch dann in der Bilanz, wenn es nicht mehr läuft.
    public subscript(id: Posten.ID) -> Posten {
        var eintrag = posten[id] ?? Posten(id)
        eintrag.heute = heute[id, default: 0]
        return eintrag
    }

    private func rang(_ id: Posten.ID, _ mass: Mass) -> Double {
        switch mass {
        case .kerne: kerneImSchnitt[id, default: 0]
        case .speicher: posten[id]?.speicherGB ?? 0
        case .heute: heute[id, default: 0]
        }
    }

    private func istWach(_ id: Posten.ID) -> Bool { ruht[id, default: Self.geduld] < Self.geduld }

    private func gehoertDazu(_ id: Posten.ID, _ mass: Mass) -> Bool {
        if mass != .heute, id.gruppe == .geister, let geist = posten[id], geist.exemplare > 0 { return true }
        return switch mass {
        case .kerne: istWach(id)
        case .speicher: rang(id, mass) >= 0.05
        case .heute: rang(id, mass) >= 30
        }
    }

    /// Wer dazukommt, stellt sich hinten an. So verrutscht zwischen zwei Umstellungen niemand.
    private func neue(_ mass: Mass, neben bisher: [Posten.ID]) -> [Posten.ID] {
        let schonDa = Set(bisher)
        return (mass == .heute ? Array(heute.keys) : Array(posten.keys))
            .filter { !schonDa.contains($0) && gehoertDazu($0, mass) }.sorted { rang($0, mass) > rang($1, mass) }
    }

    private func umgestellt(_ reihe: [Posten.ID], _ mass: Mass) -> [Posten.ID] {
        var geordnet: [(id: Posten.ID, rang: Double)] = []
        for id in reihe where gehoertDazu(id, mass) || (mass == .speicher && istWach(id)) {
            let rang = rang(id, mass)
            geordnet.insert((id, rang), at: geordnet.firstIndex { rang > $0.rang * 1.15 + mass.vorsprung } ?? geordnet.endIndex)
        }
        return geordnet.map(\.id)
    }
}
