import CoreGraphics

/// Gemessen sind die Zahl der Prozesse je Programm, die Rechenzeit je Bahn und die Auslastung je Kern.
/// Wer wann an welchem Schalter steht, ist nachgestellt. In Wirklichkeit wechseln Prozesse viel zu schnell zum Zusehen.
public struct Simulation {
    public struct Bahn: Sendable {
        public internal(set) var gruppe: Gruppe?
        public internal(set) var boardingBeendet = false
        var uebrige = 0
        var phase = Flugzeug.Phase.unterwegs
        public internal(set) var verbrauch = 0.0
        var hinten = 0.0
        /// Fast alles in der Bahn darf nur auf die langsamen Kerne.
        public internal(set) var stehtHinten = false
        var mischung: [Programm: Double] = [:]
        var fleissigstes: Programm?
        var speicherJeProzess: [Programm: Double] = [:]

        var schlange: [Person] = []
        var rueckkehrer: [Person] = []
        var draussen = 0
        var amSchalter = 0
        var naechsterWechsel = 0.0

        public private(set) var wollenRechnen = 0
        var gemessen: Double { mischung.values.reduce(0, +) }
        /// Ein Prozess, der acht Kerne beschäftigt, zählt wie acht. Wer beim Zählen gerade nicht anstand, aber gerechnet hat, zählt mit.
        mutating func zaehle(neu: Bool) {
            let anzahl = max(gemessen, verbrauch < 0.05 ? 0 : max(1, verbrauch))
            // Sonst ginge bei jeder kleinen Schwankung jemand und käme gleich wieder.
            if neu || abs(anzahl - Double(wollenRechnen)) >= 0.8 { wollenRechnen = Int(anzahl.rounded()) }
        }
        func soll(_ programm: Programm) -> Double { gemessen > 0 ? Double(wollenRechnen) * mischung[programm, default: 0] / gemessen : .infinity }
        var anzahl: Int { schlange.count + rueckkehrer.count + draussen + amSchalter }
        var istVoll: Bool { schlange.count + rueckkehrer.count >= Hallenplan.plaetze }

        /// Rückt vorn jemand auf, ist hinten kurz ein Platz frei. Deshalb gilt eine Bahn schon knapp davor als voll.
        public var ohnePlatz: Int { schlange.count + rueckkehrer.count >= Hallenplan.plaetze - 2 ? draussen : 0 }
    }

    public struct Schalter: Sendable {
        public internal(set) var auslastung: Double
        public let istLangsam: Bool
        var gast: Person?
        var gastSeit = 0.0
        var naechster: Person?
        var freiAb: Double
        var aufrufe = 0

        var figuren: [Person] { [gast, naechster].compactMap(\.self) }
        public var schlaeft: Bool { auslastung < 0.1 && figuren.isEmpty }
        var istAusgelastet: Bool { auslastung >= 0.85 }
    }

    static let bedienzeit = 5.0
    private static let vorlauf = 3.0
    private static let abschied = 1.2
    private static let glaettung = 0.3

    private var belegung = Belegung()
    public private(set) var bahnen = (0..<Hallenplan.bahnen).map { _ in Bahn() }
    public private(set) var schalter: [Schalter] = []
    public private(set) var amMeisten: Int?
    private var abgaenge: [Person] = []

    private var zeit = 0.0
    private var letzteID = 0
    private var rollbahnFreiAb = 0.0

    public init() {}

    /// - Parameter bahnen: Wer vor dem Neustart welche Bahn hatte.
    public init(wie bahnen: [Gruppe?]) { belegung = Belegung(wie: bahnen) }

    public var personen: [Person] {
        bahnen.flatMap { $0.schlange + $0.rueckkehrer } + schalter.flatMap(\.figuren) + abgaenge
    }

    public func bedienung(_ nummer: Int) -> (bahn: Int, anteil: Double)? {
        schalter[nummer].gast.map { ($0.figur.bahn, min(1, (zeit - schalter[nummer].gastSeit) / Self.bedienzeit)) }
    }

    /// - Parameter ohneZuschauer: Dann springt alles gleich an seinen Platz, statt sich hinzubewegen.
    public mutating func uebernimm(_ stand: Stand, neuBeginnen: Bool, nach sekunden: Double = 2, ohneZuschauer: Bool = false) {
        let neu = neuBeginnen || schalter.count != stand.auslastung.count
        let anteil = neu ? 1 : gewicht(Self.glaettung, nach: sekunden)
        func glatt(_ alt: Double, _ wert: Double, _ anteil: Double) -> Double { alt + (wert - alt) * anteil }

        belegung.uebernimm(stand, neuBeginnen: neu, nach: sekunden)
        var frische = Set<Int>()
        for i in bahnen.indices {
            if neu || (ohneZuschauer && bahnen[i].gruppe != belegung.plaetze[i]) {
                frische.insert(i)
                bahnen[i] = Bahn(gruppe: belegung.plaetze[i], phase: belegung.plaetze[i] == nil ? .unterwegs : .amGate)
            } else if ohneZuschauer, bahnen[i].gruppe != nil {
                bahnen[i].phase = .amGate
            }
            bahnen[i].boardingBeendet = bahnen[i].gruppe != nil && bahnen[i].gruppe != belegung.plaetze[i]
        }
        let nachBahn = Dictionary(grouping: stand.posten) { bahn($0.id.gruppe) }
        for i in bahnen.indices {
            let posten = nachBahn[i, default: []]
            if bahnen[i].boardingBeendet {
                bahnen[i].uebrige = stand.posten.filter { $0.id.gruppe == bahnen[i].gruppe }.reduce(0) { $0 + $1.wollenRechnen }
                bahnen[i].mischung = [:]
                bahnen[i].verbrauch = 0
                bahnen[i].hinten = 0
                bahnen[i].stehtHinten = false
                bahnen[i].zaehle(neu: true)
                continue
            }
            let gezaehlt = posten.anstehende, anteil = frische.contains(i) ? 1 : anteil
            for programm in Set(bahnen[i].mischung.keys).union(gezaehlt.keys) {
                let wert = glatt(bahnen[i].mischung[programm, default: 0], Double(gezaehlt[programm, default: 0]), anteil)
                bahnen[i].mischung[programm] = wert < 0.05 ? nil : wert
            }
            bahnen[i].speicherJeProzess = posten.speicherJeProzess
            bahnen[i].fleissigstes = posten.fleissigstes ?? bahnen[i].fleissigstes
            bahnen[i].verbrauch = glatt(bahnen[i].verbrauch, posten.verbrauch, anteil)
            bahnen[i].zaehle(neu: neu || ohneZuschauer)
            let anteilHinten = posten.verbrauch > 0 ? posten.filter(\.stehtHinten).verbrauch / posten.verbrauch : 0
            bahnen[i].hinten = stand.sparkerne > 0 ? bahnen[i].verbrauch * anteilHinten : 0
            if posten.verbrauch > 0 { bahnen[i].stehtHinten = stand.sparkerne > 0 && anteilHinten > (bahnen[i].stehtHinten ? 0.6 : 0.9) }
        }
        if neu {
            schalter = stand.auslastung.enumerated().map { Schalter(auslastung: $1, istLangsam: $0 < stand.sparkerne, freiAb: 0) }
        } else {
            for i in schalter.indices { schalter[i].auslastung = glatt(schalter[i].auslastung, stand.auslastung[i], anteil) }
        }
        if neu || ohneZuschauer { stelleAuf() }
        if let spitze = bahnen.indices.max(by: { bahnen[$0].verbrauch < bahnen[$1].verbrauch }) {
            let bisher = amMeisten.map { bahnen[$0].verbrauch } ?? 0
            if bahnen[spitze].verbrauch < 0.05 { amMeisten = nil } else if bahnen[spitze].verbrauch > bisher * 1.2 { amMeisten = spitze }
        }
    }

    public func bahn(_ gruppe: Gruppe) -> Int { bahnen.firstIndex { $0.gruppe == gruppe && !$0.boardingBeendet } ?? Belegung.rest }

    private mutating func stelleAuf() {
        abgaenge = []
        for i in schalter.indices {
            schalter[i].gast = nil
            schalter[i].naechster = nil
            schalter[i].freiAb = zeit + Self.gestreut(i) * Self.bedienzeit
        }
        for i in bahnen.indices {
            let soll = bahnen[i].wollenRechnen
            bahnen[i].schlange = []
            for platz in 0..<min(soll, Hallenplan.plaetze) {
                guard let figur = neueFigur(i) else { break }
                bahnen[i].schlange.append(Person(figur, auf: Hallenplan.bahnwege[i], bei: Hallenplan.stelle(platz, in: i)))
            }
            bahnen[i].rueckkehrer = []
            bahnen[i].draussen = soll - bahnen[i].schlange.count
            bahnen[i].amSchalter = 0
        }
    }

    public mutating func weiter(um dauer: Double) {
        zeit += dauer
        for i in schalter.indices { bediene(i, dauer) }
        for i in bahnen.indices {
            fliege(i)
            if bahnen[i].boardingBeendet { raeume(i) } else { gleicheAn(i) }
            fuehreZurueck(i, dauer)
            lassEin(i)
            rueckeAuf(i, dauer)
        }
        for i in abgaenge.indices { abgaenge[i].laufe(bis: .infinity, dauer) }
        abgaenge.removeAll(where: \.istAmZiel)
    }

    private mutating func bediene(_ i: Int, _ dauer: Double) {
        if var gast = schalter[i].gast {
            let vorbei = zeit - schalter[i].gastSeit
            if gast.ansage == nil, vorbei >= Self.bedienzeit - Self.abschied {
                if hatGenug(gast.figur) { gast.sage(.fertig) } else if !bleibt(gast, an: i) { gast.sage(.nochmal) }
            }
            gast.laufe(bis: .infinity, dauer)
            schalter[i].gast = gast
            if vorbei >= Self.bedienzeit {
                if gast.ansage == nil { schalter[i].gastSeit = zeit } else { verabschiede(gast, von: i) }
            }
        }
        if var naechster = schalter[i].naechster {
            let strecke = naechster.strecke
            naechster.laufe(bis: schalter[i].gast == nil ? strecke.laenge : strecke.laengen[strecke.laengen.count - 2], dauer)
            let istDa = naechster.istAmZiel
            schalter[i].naechster = istDa ? nil : naechster
            if istDa {
                schalter[i].gast = naechster
                schalter[i].gastSeit = zeit
            }
        } else if schalter[i].auslastung >= 0.05 {
            let gleichFrei = schalter[i].istAusgelastet && zeit - schalter[i].gastSeit >= Self.bedienzeit - Self.vorlauf
            if schalter[i].gast == nil ? schalter[i].freiAb <= zeit : gleichFrei { rufe(zu: i) }
        }
    }

    private func bleibt(_ gast: Person, an i: Int) -> Bool {
        guard schalter[i].auslastung >= 0.5, schalter[i].naechster == nil else { return false }
        let anteile = zuteilung(langsam: schalter[i].istLangsam)
        return anteile[gast.figur.bahn] > 0 && !bahnen.indices.contains { anteile[$0] > 0 && !bahnen[$0].schlange.isEmpty }
    }

    private mutating func rufe(zu i: Int) {
        guard let b = naechsteBahn(fuer: i), !bahnen[b].schlange.isEmpty else { return }
        var person = bahnen[b].schlange.removeFirst()
        bahnen[b].amSchalter += 1
        person.biegeAb(auf: person.strecke.ab(person.stelle, dann: Hallenplan.zumSchalter(Hallenplan.schalter(i, von: schalter.count))))
        schalter[i].naechster = person
    }

    /// Teilt die Schalter von links nach rechts nach gemessener Rechenzeit auf die Bahnen auf, damit sich Wege nicht kreuzen.
    private mutating func naechsteBahn(fuer i: Int) -> Int? {
        let anteile = zuteilung(langsam: schalter[i].istLangsam)
        let gesamt = anteile.reduce(0, +)
        guard gesamt >= 0.01 else { return nil }
        schalter[i].aufrufe += 1
        let gleiche = schalter.indices.filter { schalter[$0].istLangsam == schalter[i].istLangsam }
        let offen = gleiche.reduce(0) { $0 + schalter[$1].auslastung }
        let links = gleiche.prefix { $0 < i }.reduce(0) { $0 + schalter[$1].auslastung }
        var rest = (links + schalter[i].auslastung * Self.gestreut(schalter[i].aufrufe)) / offen * gesamt
        for b in bahnen.indices where anteile[b] > 0 {
            if rest < anteile[b] { return b }
            rest -= anteile[b]
        }
        return anteile.lastIndex { $0 > 0 }
    }

    private func zuteilung(langsam: Bool) -> [Double] {
        let gesamt = bahnen.reduce(0) { $0 + $1.verbrauch }
        guard gesamt >= 0.05 else { return bahnen.map { _ in 0 } }
        let mass = schalter.reduce(0) { $0 + $1.auslastung } / gesamt
        let langsame = schalter.filter(\.istLangsam).reduce(0) { $0 + $1.auslastung }
        let hintenGesamt = bahnen.reduce(0) { $0 + $1.hinten } * mass
        let gedraenge = hintenGesamt > langsame ? langsame / hintenGesamt : 1
        var frei = max(0, langsame - hintenGesamt)
        return bahnen.map { bahn in
            let vorn = (bahn.verbrauch - bahn.hinten) * mass, aufLangsamen = min(vorn, frei)
            frei -= aufLangsamen
            return langsam ? bahn.hinten * mass * gedraenge + aufLangsamen : vorn - aufLangsamen
        }
    }

    private mutating func verabschiede(_ gast: Person, von i: Int) {
        var gast = gast
        let b = gast.figur.bahn
        bahnen[b].amSchalter -= 1
        if gast.ansage == .fertig {
            gast.biegeAb(auf: Hallenplan.durchsTor(i, von: schalter.count), hinaus: true)
            abgaenge.append(gast)
        } else {
            gast.biegeAb(auf: Hallenplan.zurueck(i, von: schalter.count, zu: b))
            reiheEin(gast, in: b)
        }
        schalter[i].gast = nil
        let last = max(0.05, schalter[i].auslastung)
        schalter[i].freiAb = schalter[i].istAusgelastet ? zeit : zeit + min(20, Self.bedienzeit * (1 / last - 1))
    }

    private mutating func fliege(_ i: Int) {
        let naechster = belegung.plaetze[i]
        switch bahnen[i].phase {
        case .amGate where bahnen[i].gruppe == nil && naechster != nil:
            bahnen[i].gruppe = naechster
        case .amGate where bahnen[i].boardingBeendet && bahnen[i].anzahl == 0 && !abgaenge.contains { $0.figur.bahn == i } && rollbahnFreiAb <= zeit:
            bahnen[i] = Bahn(gruppe: nil, phase: .startet(seit: zeit))
            rollbahnFreiAb = zeit + Flugzeug.rollbahnZeit
        case .startet(let seit) where zeit - seit >= Flugzeug.startdauer:
            bahnen[i].phase = .unterwegs
        case .unterwegs where naechster != nil && rollbahnFreiAb <= zeit:
            bahnen[i].phase = .landet(seit: zeit)
            rollbahnFreiAb = zeit + Flugzeug.ankunftsdauer(i)
        case .landet(let seit) where zeit - seit >= Flugzeug.ankunftsdauer(i):
            bahnen[i].phase = .amGate
        default: break
        }
    }

    public func flugzeug(_ i: Int) -> Flugzeug? {
        switch bahnen[i].phase {
        case .amGate: .amGate(i)
        case .unterwegs: nil
        case .startet(let seit): .startend(i, nach: zeit - seit)
        case .landet(let seit): .landend(i, nach: zeit - seit)
        }
    }

    private mutating func raeume(_ i: Int) {
        bahnen[i].draussen = 0
        guard bahnen[i].naechsterWechsel <= zeit, let letzte = bahnen[i].schlange.popLast() else { return }
        zieheUm(letzte, von: i)
        bahnen[i].naechsterWechsel = zeit + 0.25
    }

    private mutating func zieheUm(_ person: Person, von i: Int) {
        var person = person
        guard bahnen[i].uebrige > 0, !bahnen[Belegung.rest].istVoll else {
            person.biegeAb(auf: Hallenplan.bahnwege[i].zurueck(von: person.stelle), hinaus: true)
            abgaenge.append(person)
            return
        }
        bahnen[i].uebrige -= 1
        person.zieheUm(nach: Belegung.rest, auf: Hallenplan.umzug(von: person.stelle, in: i, nach: Belegung.rest))
        reiheEin(person, in: Belegung.rest)
    }

    private mutating func reiheEin(_ person: Person, in b: Int) {
        let platz = bahnen[b].rueckkehrer.firstIndex { $0.nochZuGehen > person.nochZuGehen } ?? bahnen[b].rueckkehrer.endIndex
        bahnen[b].rueckkehrer.insert(person, at: platz)
    }

    private mutating func gleicheAn(_ i: Int) {
        guard bahnen[i].naechsterWechsel <= zeit else { return }
        let unterschied = bahnen[i].wollenRechnen - bahnen[i].anzahl
        let schrumpft = unterschied < -5 || (unterschied < 0 && bahnen[i].verbrauch < 1)

        if unterschied > 0 {
            bahnen[i].draussen += max(1, unterschied / 8)
        } else if schrumpft, bahnen[i].draussen > 0 {
            bahnen[i].draussen = max(0, bahnen[i].draussen - max(1, -unterschied / 8))
        } else if schrumpft, var letzte = bahnen[i].schlange.popLast() {
            letzte.sage(.pause)
            letzte.biegeAb(auf: letzte.strecke.zurueck(von: letzte.stelle), hinaus: true)
            abgaenge.append(letzte)
        } else {
            return
        }
        bahnen[i].naechsterWechsel = zeit + (abs(unterschied) > 8 ? 0.25 : 0.5)
    }

    private mutating func fuehreZurueck(_ i: Int, _ dauer: Double) {
        var querende = schalter.compactMap(\.naechster).filter { $0.schwung > 0 }.map(\.ort)
        if i != Belegung.rest { querende += bahnen[Belegung.rest].rueckkehrer.filter { $0.figur.jacke != Belegung.rest }.map(\.ort) }
        var abstand = -Hallenplan.platzbreite
        for k in bahnen[i].rueckkehrer.indices {
            let person = bahnen[i].rueckkehrer[k]
            let voraus = person.strecke.ort(person.stelle + 40)
            var ziel = person.strecke.laenge - abstand - Hallenplan.platzbreite
            if querende.contains(where: { hypot($0.x - voraus.x, $0.y - voraus.y) < 30 }) { ziel = min(ziel, person.stelle + 10) }
            bahnen[i].rueckkehrer[k].laufe(bis: ziel, dauer)
            abstand = bahnen[i].rueckkehrer[k].nochZuGehen
        }
        if bahnen[i].boardingBeendet, let erster = bahnen[i].rueckkehrer.first, erster.istAmZiel {
            var amEingang = erster
            amEingang.biegeAb(auf: Hallenplan.bahnwege[i], bei: Hallenplan.einfaedeln)
            bahnen[i].rueckkehrer.removeFirst()
            zieheUm(amEingang, von: i)
            return
        }
        guard var erster = bahnen[i].rueckkehrer.first, erster.istAmZiel, istFrei(i, ab: Hallenplan.einfaedeln) else { return }
        erster.biegeAb(auf: Hallenplan.bahnwege[i], bei: Hallenplan.einfaedeln)
        erster.sage(nil)
        bahnen[i].rueckkehrer.removeFirst()
        bahnen[i].schlange.append(erster)
    }

    private func istFrei(_ i: Int, ab stelle: Double) -> Bool {
        bahnen[i].schlange.count < Hallenplan.plaetze
            && (bahnen[i].schlange.last?.stelle ?? .infinity) >= stelle + Hallenplan.platzbreite
            && !abgaenge.contains { $0.ansage == .pause && $0.figur.bahn == i }
    }

    private mutating func lassEin(_ i: Int) {
        guard bahnen[i].draussen > 0, !bahnen[i].istVoll, istFrei(i, ab: 0) else { return }
        guard (bahnen[i].rueckkehrer.first?.nochZuGehen ?? .infinity) > Hallenplan.einfaedeln else { return }
        bahnen[i].draussen -= 1
        guard let figur = neueFigur(i) else { return }
        bahnen[i].schlange.append(Person(figur, auf: Hallenplan.bahnwege[i]))
    }

    private mutating func rueckeAuf(_ i: Int, _ dauer: Double) {
        var vordermann = Double.infinity
        for platz in bahnen[i].schlange.indices {
            let ziel = min(Hallenplan.stelle(platz, in: i), vordermann - Hallenplan.platzbreite)
            bahnen[i].schlange[platz].laufe(bis: ziel, dauer)
            vordermann = bahnen[i].schlange[platz].stelle
        }
    }

    /// Goldener Schnitt: verteilt 0, 1, 2 … gleichmäßig zwischen 0 und 1, Nachbarn weit auseinander.
    private static func gestreut(_ nummer: Int) -> Double { (Double(nummer) * 0.618_034).truncatingRemainder(dividingBy: 1) }

    private mutating func neueFigur(_ i: Int) -> Figur? {
        guard let programm = naechstesProgramm(i) else { return nil }
        letzteID += 1
        return Figur(id: letzteID, bahn: i, jacke: i, istGeist: bahnen[i].gruppe == .geister,
                     programm: programm, speicherGB: bahnen[i].speicherJeProzess[programm, default: 0])
    }

    /// Das Programm, das in der Bahn gemessen an seinem Anteil am meisten fehlt (Verfahren nach Sainte-Laguë).
    private func naechstesProgramm(_ i: Int) -> Programm? {
        let bahn = bahnen[i]
        let da = zuSehen(i)
        func rang(_ eintrag: (key: Programm, value: Double)) -> (Double, String) {
            (eintrag.value / Double(2 * da[eintrag.key, default: 0] + 1), eintrag.key.name)
        }
        return bahn.mischung.max { rang($0) < rang($1) }?.key ?? bahn.fleissigstes
    }

    private func hatGenug(_ figur: Figur) -> Bool {
        let bahn = bahnen[figur.bahn]
        let gleiche = zuSehen(figur.bahn)[figur.programm, default: 0]
        return bahn.anzahl > bahn.wollenRechnen || Double(gleiche) > bahn.soll(figur.programm) + 0.8
    }

    private func zuSehen(_ i: Int) -> [Programm: Int] {
        let amSchalter = schalter.flatMap(\.figuren).filter { $0.figur.bahn == i }
        let bahn = bahnen[i]
        return (bahn.schlange + bahn.rueckkehrer + amSchalter).reduce(into: [:]) { $0[$1.figur.programm, default: 0] += 1 }
    }
}
