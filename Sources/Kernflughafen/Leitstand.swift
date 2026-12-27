import Flughafen
import Foundation
import Observation

@MainActor @Observable
final class Leitstand {
    struct Anzeige: Equatable {
        var wollenRechnen = 0
        var amMeisten: Gruppe?
        var kerne = ""
        /// Nur solange der Speicher knapp ist.
        var speicherfresser: Gruppe?
        var speicher = ""
        var alter: Int?
        var haengt = false
        /// Wie viele Programme den Apps gerade Platz machen. Ohne Stau niemand.
        var machenPlatz: Int?
    }

    /// Was jede Messung ändert. Die Oberfläche erfährt davon über `ausgabe`, und die wartet, solange niemand hinsieht:
    /// Ein verdecktes Fenster neu zu zeichnen kostete mehr als alles andere, was die App tut.
    private struct Messwerte {
        var anzeige = Anzeige()
        var stand: Stand?
        var rangliste = Rangliste()
        var verlauf = Verlauf()
        var tagesverlauf = Tagesverlauf()
        var platzmacher = Platzmacher()
    }
    @ObservationIgnored private var werte = Messwerte()
    @ObservationIgnored private var hatNeues = false
    private var ausgabe = 0
    private var gezeigte: Messwerte {
        _ = ausgabe
        return werte
    }

    var anzeige: Anzeige { gezeigte.anzeige }
    /// Die Menüleiste neu zu zeichnen ist teuer, deshalb ändert sich ihre Zahl selten.
    private(set) var imMenueschild = 0
    @ObservationIgnored private var menueschildSeit = Date.distantPast
    var stand: Stand? { gezeigte.stand }
    var istLive: Bool { stand != nil && anzeige.alter == nil }
    private var rangliste: Rangliste { gezeigte.rangliste }
    var verlauf: Verlauf {
        get { gezeigte.verlauf }
        set { werte.verlauf = newValue }
    }
    var tagesverlauf: Tagesverlauf { gezeigte.tagesverlauf }
    var zeigtTag = UserDefaults.standard.bool(forKey: "zeigtTag") {
        didSet { sichere(zeigtTag, "zeigtTag") }
    }
    var zeigerAufVerlauf: CGFloat?
    /// Steht still, auch wenn der Abschnitt noch läuft. Sonst wanderten die Zeilen unter dem Zeiger weg.
    struct Rueckblick {
        let beginn: Date, ende: Date
        let reihe: [Posten.ID]
        let wartende: [Posten.ID: Double]
    }
    private(set) var rueckblick: Rueckblick?
    var gewaehlt: Gruppe? { didSet { halle.gewaehlt = gewaehlt } }
    var mass = Mass.kerne
    var spalteOffen = UserDefaults.standard.object(forKey: "spalteOffen") as? Bool ?? true {
        didSet {
            sichere(spalteOffen, "spalteOffen")
            // Eine verschwundene Spalte meldet nicht mehr, dass der Zeiger sie verlässt.
            halle.hervorgehoben = nil
        }
    }
    var aufgeklappt: Posten.ID?
    var frage: [Posten] = []
    /// Bis zur nächsten Messung steht in der Liste noch, wer eben erst wieder vor durfte.
    private var vorgelassene: Set<Posten.ID> = []
    /// Diese Anordnungen gelten auch nach dem nächsten Start der App wieder.
    private var dauerhafte: Set<Posten.ID> = UserDefaults.standard.lies("dauerhaftHinten") ?? [] {
        didSet { UserDefaults.standard.schreibe(dauerhafte, "dauerhaftHinten") }
    }
    private var beendete: [Posten.ID: (seit: ContinuousClock.Instant, prozesse: Set<Ausweis>)] = [:]

    /// Kurz danach wechselt niemand den Platz, sonst trifft der Klick den Falschen. Ein Zeiger, der nur dort liegt, hält nichts auf.
    @ObservationIgnored var zeigerInListeBewegt = Date.distantPast
    @ObservationIgnored let halle = HallenAnsicht()
    @ObservationIgnored let karten = Kartenzeiger()
    @ObservationIgnored private var gestreifter: HallenAnsicht.Gegenstand?
    @ObservationIgnored private let messung = Messung()
    @ObservationIgnored private(set) var simulation = Simulation()
    @ObservationIgnored private(set) var gemessenUm = Date.now
    @ObservationIgnored private var zuSehenSeit = Date.now
    /// Was sich hinter anderen Fenstern geändert hat, steht beim Auftauchen gleich richtig da, statt vor aller Augen umzuziehen.
    var istGeradeAufgetaucht: Bool { zuSehenSeit.timeIntervalSinceNow > -1 }
    @ObservationIgnored private var brauchtVorlauf = false
    @ObservationIgnored private var verlaufGesichert = Date.now
    @ObservationIgnored private var stauwache = Stauwache()
    @ObservationIgnored private var speicherwache = Speicherwache()
    private var fertigwache = Fertigwache()
    /// Der Name in den Einstellungen stammt aus 3.3.
    var appsZuerst = UserDefaults.standard.bool(forKey: "machtVonSelbstPlatz") {
        didSet {
            sichere(appsZuerst, "machtVonSelbstPlatz")
            if appsZuerst, let stand { stauwache.nimmStauAn(simulation.bahnen.reduce(0) { $0 + $1.wollenRechnen }, kerne: stand.auslastung.count) }
            regelePlatz()
        }
    }
    @ObservationIgnored var beiStau: (_ wartende: Int, _ kerne: Int) -> Void = { _, _ in }
    @ObservationIgnored var beiFertig: (Fertigwache.Fertig) -> Void = { _ in }
    @ObservationIgnored var holeErlaubnis: () async -> Bool = { false }

    private static let haengtNach = 8.0
    private let spieltFilm: Bool

    init(spieltFilm: Bool = false) {
        self.spieltFilm = spieltFilm
        if spieltFilm {
            zeigtTag = false
            appsZuerst = false
        }
        halle.vorJedemBild = { [weak self] dauer in
            guard let self, halle.istZuSehen else { return }
            if hatNeues { beschrifte(um: .now) }
            guard istLive else { return }
            if brauchtVorlauf { laufeVor() }
            bewege(um: dauer)
        }
    }

    func zeigeNeues() { ausgabe += 1 }

    /// Der Film stellt die App um. Das soll die Einstellungen der echten nicht ändern.
    private func sichere(_ wert: Bool, _ name: String) {
        if !spieltFilm { UserDefaults.standard.set(wert, forKey: name) }
    }

    func zeige(auf ort: CGPoint?) {
        let bahn = ort.flatMap(halle.bahn).flatMap { gruppe($0) == nil ? nil : $0 }
        halle.gestreift = bahn
        halle.genannt = ort.flatMap(figur)
        let neuer = ort.flatMap(halle.gegenstand)
        if let neuer { karten.betritt(neuer) } else if let gestreifter { karten.verlaesst(gestreifter) }
        gestreifter = neuer
        halle.zeigeHand(bahn != nil || halle.genannt != nil)
    }

    /// Hinter den Schildern gehen Leute vorbei. Wer aufs Schild zeigt, meint das Schild.
    private func figur(bei ort: CGPoint) -> Figur? {
        guard halle.gegenstand(bei: ort) == nil else { return nil }
        return halle.figur(bei: ort).flatMap { id in simulation.personen.first { $0.id == id }?.figur }
    }

    func waehle(bei ort: CGPoint) {
        let figur = figur(bei: ort)
        let gruppe = (figur?.bahn ?? halle.bahn(bei: ort)).flatMap(gruppe)
        let warGewaehlt = gruppe == gewaehlt && spalteOffen, warAufgeklappt = aufgeklappt
        rueckblick = nil
        gewaehlt = gruppe
        aufgeklappt = figur.flatMap { figur in liste.first { $0.id.programm == figur.programm }?.id }
        if warGewaehlt, aufgeklappt == nil || aufgeklappt == warAufgeklappt {
            gewaehlt = nil
            aufgeklappt = nil
        }
        if gewaehlt != nil { spalteOffen = true }
    }

    func blickeZurueck(auf abschnitt: Tagesverlauf.Abschnitt?) {
        gewaehlt = nil
        aufgeklappt = nil
        rueckblick = abschnitt.map {
            let anstehende = $0.anstehende
            return Rueckblick(beginn: $0.beginn, ende: min($0.beginn.addingTimeInterval(Tagesverlauf.laenge), gemessenUm),
                              reihe: anstehende.map(\.id), wartende: Dictionary(uniqueKeysWithValues: anstehende.map { ($0.id, $0.wartende) }))
        }
        if rueckblick != nil { spalteOffen = true }
    }

    /// Der nächste Abschnitt davor (-1) oder danach (1), über Lücken hinweg.
    func nachbar(_ richtung: Int) -> Tagesverlauf.Abschnitt? {
        guard let rueckblick else { return nil }
        let bekannte = tagesverlauf.abschnitte.filter(\.kenntProgramme)
        return richtung < 0 ? bekannte.last { $0.beginn < rueckblick.beginn } : bekannte.first { $0.beginn > rueckblick.beginn }
    }

    func zeige(_ gruppe: Gruppe) {
        rueckblick = nil
        gewaehlt = gruppe
        spalteOffen = true
    }

    private func gruppe(_ bahn: Int) -> Gruppe? { simulation.bahnen[bahn].gruppe }
    func bahn(_ gruppe: Gruppe) -> Int { simulation.bahn(gruppe) }
    /// Über `stand` erfährt SwiftUI, dass sich die Simulation geändert hat.
    var bahnen: [Simulation.Bahn] { stand == nil ? [] : simulation.bahnen }

    var liste: [Posten] { rueckblick.map { $0.reihe.map(posten) } ?? rangliste.liste(nach: mass, istGewaehlt) }
    private func istGewaehlt(_ gruppe: Gruppe) -> Bool {
        gewaehlt == nil || gruppe == gewaehlt || (gewaehlt == .rest && simulation.bahn(gruppe) == simulation.bahn(.rest))
    }
    var geister: [Posten] { rangliste.liste(nach: .speicher) { $0 == .geister }.filter { !$0.eigene.isEmpty } }
    /// Gleiche Zahl, gleicher Balken. Sonst sähe die sortierte Liste unsortiert aus.
    func wert(_ posten: Posten) -> Double { rueckblick.map { $0.wartende[posten.id, default: 0] } ?? mass.gerundet(posten) }

    func stelle(_ posten: [Posten], hinten: Bool) {
        if hinten {
            schicke(posten)
        } else {
            let aufgehoben = posten.reduce(into: Set()) { $0.formUnion($1.anordnungen) }
            dauerhafte.subtract(aufgehoben)
            werte.platzmacher.nimmAus(aufgehoben.union(posten.map(\.id)))
            lassVor(aufgehoben)
        }
    }

    private func schicke(_ posten: [Posten]) {
        vorgelassene.subtract(posten.map(\.id))
        Task { await messung.schickeNachHinten(posten) }
    }

    private func lassVor(_ aufgehoben: Set<Posten.ID>) {
        vorgelassene.formUnion(aufgehoben)
        Task { await messung.lassVor(aufgehoben) }
    }

    private func regelePlatz() {
        guard let stand = werte.stand, !spieltFilm else { return }
        if appsZuerst, Platzautomatik.machtPlatz(schon: werte.platzmacher.istAn, istStau: stauwache.istStau, ruhe: Rechner.ruhe) {
            werte.platzmacher.beginne()
            let naechste = werte.platzmacher.merke(stand)
            if !naechste.isEmpty { schicke(naechste) }
        } else if werte.platzmacher.istAn {
            lassVor(werte.platzmacher.beende().subtracting(dauerhafte))
        }
    }

    /// Die drei häufigsten. Nach Rechenzeit wechselten sie bei jeder Messung.
    var platzMachende: [String] {
        let anzahl = gezeigte.platzmacher.machenPlatz.reduce(into: [String: Int]()) { $0[$1.programm.titel, default: 0] += 1 }
        let namen = anzahl.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        return namen.prefix(3) + (namen.count > 3 ? [wort(de: "andere", en: "others")] : [])
    }

    func bleibtHinten(_ posten: Posten) -> Bool { !dauerhafte.isDisjoint(with: posten.anordnungen) }
    func lass(_ posten: Posten, dauerhaftHinten: Bool) {
        if dauerhaftHinten { dauerhafte.formUnion(posten.anordnungen) } else { dauerhafte.subtract(posten.anordnungen) }
    }

    /// Wer gerade am meisten rechnet, für die Menüleiste.
    var vielrechner: [Simulation.Bahn] { Array(bahnen.filter { $0.gruppe != nil && $0.verbrauch >= 0.1 }.sorted { $0.verbrauch > $1.verbrauch }.prefix(3)) }
    func posten(_ id: Posten.ID) -> Posten { rangliste[id] }
    func posten(_ gruppe: Gruppe) -> [Posten] { rangliste.liste(nach: .kerne) { $0 == gruppe } }
    var hintere: [Posten] { rangliste.liste(nach: .kerne).filter { !$0.anordnungen.isSubset(of: vorgelassene) } }

    func wirdErwartet(_ id: Posten.ID) -> Bool { fertigwache.erwartet(id) }

    func erwarte(_ posten: Posten, _ an: Bool) {
        guard an else { return fertigwache.vergiss(posten.id) }
        fertigwache.erwarte(posten)
        Task { if await !holeErlaubnis() { fertigwache.vergiss(posten.id) } }
    }

    enum Abschied { case keiner, laeuft, klemmt }

    func abschied(_ posten: Posten) -> Abschied {
        guard let beendet = beendete[posten.id], !beendet.prozesse.isDisjoint(with: posten.eigene) else { return .keiner }
        return beendet.seit.duration(to: .now) < .seconds(6) ? .laeuft : .klemmt
    }

    func beende(_ posten: Posten) {
        // Was seit dem ersten Versuch neu gestartet ist, klemmt nicht.
        let klemmende = abschied(posten) == .klemmt ? beendete[posten.id]?.prozesse.intersection(posten.eigene) : nil
        posten.beende(klemmende ?? posten.eigene, sofort: klemmende != nil)
        fertigwache.vergiss(posten.id)
        beendete[posten.id] = (.now, klemmende ?? posten.eigene)
    }

    func verabschiede() async {
        sichereVerlauf()
        await messung.beende()
    }

    private func ladeVerlauf() {
        werte.tagesverlauf = UserDefaults.standard.lies("tagesverlauf") ?? werte.tagesverlauf
        guard let alter: Verlauf = UserDefaults.standard.lies("verlauf"), let letzter = alter.punkte.last else { return }
        werte.verlauf = alter
        simulation = Simulation(wie: letzter.bahnen.map(\.gruppe))
    }

    private func sichereVerlauf() {
        UserDefaults.standard.schreibe(verlauf, "verlauf")
        UserDefaults.standard.schreibe(tagesverlauf, "tagesverlauf")
        UserDefaults.standard.sichere()
        verlaufGesichert = .now
    }

    func betreibe() async {
        #if !os(Linux)
        // Sonst legt macOS die App bei verdecktem Fenster schlafen, und der Verlauf bekäme Lücken.
        let betrieb = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Messen")
        defer { ProcessInfo.processInfo.endActivity(betrieb) }
        #endif
        ladeVerlauf()
        zeigeNeues()
        await messung.beginne(mit: dauerhafte)
        async let messen: Void = miss()
        async let beschriften: Void = beschrifte()
        _ = await (messen, beschriften)
    }

    private func miss() async {
        while !Task.isCancelled {
            if let neu = await messung.messen() {
                uebernimm(neu)
                if verlaufGesichert.timeIntervalSinceNow < -60 { sichereVerlauf() }
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<8 where !halle.istZuSehen { try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(200)) }
            } else {
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
    }

    func uebernimm(_ neu: Stand, um zeit: Date = .now) {
        let alter = zeit.timeIntervalSince(gemessenUm), neuBeginnen = werte.stand == nil || alter > Verlauf.laengsterAbstand
        let sekunden = max(2, alter), istVerdeckt = !halle.istZuSehen && !spieltFilm
        simulation.uebernimm(neu, neuBeginnen: neuBeginnen, nach: sekunden, ohneZuschauer: istVerdeckt)
        werte.rangliste.uebernimm(neu, neuBeginnen: neuBeginnen, haeltStill: zeigerInListeBewegt.timeIntervalSinceNow > -3, nach: sekunden)
        werte.verlauf.merke(simulation.bahnen.map { ($0.gruppe, $0.wollenRechnen) }, um: zeit)
        werte.tagesverlauf.merke(neu.posten, um: zeit, nach: sekunden)
        werte.stand = neu
        gemessenUm = zeit
        if neuBeginnen { stauwache.unterbrich() }
        speicherwache.merke(neu, um: zeit)
        if !fertigwache.istLeer { fertigwache.merke(Set(neu.posten.map(\.id)), um: zeit).forEach(beiFertig) }
        let wartende = simulation.bahnen.reduce(0) { $0 + $1.wollenRechnen }
        let stautSichNeu = stauwache.merke(wartende, kerne: neu.auslastung.count, um: zeit)
        regelePlatz()
        if stautSichNeu { beiStau(wartende, neu.auslastung.count) }
        hatNeues = neuBeginnen || istVerdeckt
        if neuBeginnen {
            laufeVor()
        } else if istVerdeckt {
            brauchtVorlauf = true
            beschrifte(um: zeit)
        } else {
            zeigeNeues()
        }
    }

    /// Damit schon jemand an den Schaltern steht, wenn das Fenster nach vorn kommt.
    private func laufeVor() {
        brauchtVorlauf = false
        halle.tageslicht = Tageslicht(um: .now)
        for _ in 0..<200 { simulation.weiter(um: 0.05) }
        halle.zeige(simulation)
        beschrifte(um: gemessenUm)
    }

    private func beschrifte() async {
        while !Task.isCancelled {
            if halle.istZuSehen {
                halle.tageslicht = Tageslicht(um: .now)
                beschrifte(um: .now)
            } else {
                zuSehenSeit = .now
            }
            try? await Task.sleep(for: .milliseconds(300), tolerance: .milliseconds(50))
        }
    }

    func beschrifte(um jetzt: Date) {
        let alter = jetzt.timeIntervalSince(gemessenUm), haengt = min(alter, jetzt.timeIntervalSince(zuSehenSeit)) > Self.haengtNach
        var neu = Anzeige(alter: haengt || alter > Verlauf.laengsterAbstand ? Int(alter) : nil, haengt: haengt)
        let siehtJemandZu = halle.istZuSehen || spieltFilm
        if werte.stand != nil {
            if siehtJemandZu { halle.beschrifte(simulation) }
            neu.wollenRechnen = simulation.bahnen.reduce(0) { $0 + $1.wollenRechnen }
            neu.amMeisten = simulation.amMeisten.flatMap { simulation.bahnen[$0].gruppe }
            if let fresser = speicherwache.fresser {
                neu.speicherfresser = fresser.gruppe
                neu.speicher = fresser.speicherGB.alsGB
            }
            neu.machenPlatz = werte.platzmacher.istAn ? werte.platzmacher.machenPlatz.count : nil
            neu.kerne = simulation.amMeisten.map { simulation.bahnen[$0].verbrauch.alsKerne } ?? ""
        }
        if neu != werte.anzeige {
            werte.anzeige = neu
            hatNeues = true
        }
        if hatNeues, siehtJemandZu {
            hatNeues = false
            zeigeNeues()
        }
        // Ob 39 oder 40 anstehen, ist das Neuzeichnen nicht wert. Ob es überhaupt einen Stau gibt, schon.
        let kerne = ProcessInfo.processInfo.activeProcessorCount, kippt = (neu.wollenRechnen > kerne) != (imMenueschild > kerne)
        let abweichung = abs(neu.wollenRechnen - imMenueschild), geduld = kippt || abweichung * 5 > imMenueschild ? 10.0 : 60
        if abweichung > 0, jetzt.timeIntervalSince(menueschildSeit) > geduld {
            imMenueschild = neu.wollenRechnen
            menueschildSeit = jetzt
        }
    }

    func bewege(um dauer: Double) {
        simulation.weiter(um: max(0, min(dauer, 0.05)))
        halle.zeige(simulation)
    }
}
