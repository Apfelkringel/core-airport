import Flughafen
import Foundation

actor Messung {
    private struct Zaehler {
        let uhrzeit: TimeInterval
        let kerne: [KernTakte]
    }

    private var vorher: Zaehler?
    private var zeitbuch = Zeitbuch()
    private var rechner = Rechner()
    private var orte: [String: Arbeitsort?] = [:]
    private var vorhaben = Vorhabenliste()
    private var anordnungen: Set<Posten.ID> = []
    private var bilanz = Tagesbilanz(um: .now)
    private var bilanzGesichert = Date.now
    private var hinten: [Ausweis: Posten.ID] = [:]
    /// Beginn der ersten laufenden Anordnung, gezählt wie `Ausweis.start`.
    private var seit: UInt64 = 0
    /// Woher die Prozesse stammen, die diese App gebremst hat. Nur dort kann jemand ihre Bremse geerbt haben.
    private var verbuende: Set<UInt64> = []
    /// Nach einer Pause käme sonst der Durchschnitt über die ganze Pause heraus.
    private static let laengsterAbschnitt = 20.0
    #if !os(Linux)
    /// Das Lesen von `ps` blockiert und soll keinen der gemeinsamen Threads belegen.
    private let warteschlange = DispatchSerialQueue(label: "local.kernflughafen.messung", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { warteschlange.asUnownedSerialExecutor() }
    #endif

    func messen() -> Stand? {
        guard let aufnahme = rechner.nimmAuf() else { return nil }
        let jetzt = Zaehler(uhrzeit: ProcessInfo.processInfo.systemUptime, kerne: KernTakte.lesen())
        let verbrauch = zeitbuch.verbrauch(bis: aufnahme.prozesse.mapValues {
            Rechenzeit(elternPID: $0.elternPID, eigene: $0.rechenzeit, kinder: aufnahme.kinderzeiten[$0.pid], istBeendet: $0.istBeendet)
        })
        defer { vorher = jetzt }
        return vorher.flatMap { stand(von: $0, bis: jetzt, aufnahme, verbrauch) }
    }

    private func stand(von alt: Zaehler, bis neu: Zaehler, _ aufnahme: Aufnahme, _ verbrauch: [Int: Double]) -> Stand? {
        let dauer = neu.uhrzeit - alt.uhrzeit
        guard dauer > 0, dauer < Self.laengsterAbschnitt else { return nil }
        let prozesse = aufnahme.prozesse, ausweise = aufnahme.ausweise
        let ordner = ausweise.compactMapValues(\.arbeitsordner)
        var orte = ordner.compactMapValues(arbeitsort)
        vorhaben.vereinheitliche(&orte)
        var zuordnung = Zuordnung(prozesse, orte: orte, programme: prozesse.compactMapValues { rechner.programm($0) })
        // Wer schon wieder weg ist, hat keinen Namen mehr. Seine Zeit steht bei dem, der ihn gestartet hat.
        let ids = prozesse.compactMapValues { prozess -> Posten.ID? in
            guard let programm = zuordnung.programm(prozess) else { return nil }
            let ergebnis = zuordnung.ergebnis(prozess)
            return Posten.ID(gruppe: ergebnis.gruppe, programm: programm, ort: ergebnis.auftrag)
        }
        setzeDurch(prozesse, ids, ausweise)

        var posten: [Posten.ID: Posten] = [:]
        for (pid, prozess) in prozesse {
            guard let id = ids[pid] else { continue }
            let ausweis = ausweise[pid]
            var eintrag = posten[id] ?? Posten(id)
            if ids[prozess.elternPID] != id { eintrag.exemplare += 1 }
            if prozess.willRechnen { eintrag.wollenRechnen += 1 }
            eintrag.kerne += verbrauch[pid, default: 0] / dauer
            eintrag.speicherGB += ausweis?.speicherGB ?? prozess.speicherGB
            if let ausweis, ausweis.pid != getpid() {
                let start = ausweis.beginn
                if eintrag.seit.map({ start < $0 }) ?? true {
                    eintrag.seit = start
                    eintrag.ordner = ordner[pid]
                    eintrag.starter = starter(prozess, id.programm, prozesse, ids)
                }
                eintrag.eigene.insert(ausweis)
                if let anordnung = hinten[ausweis] { eintrag.anordnungen.insert(anordnung) }
            }
            posten[id] = eintrag
        }
        let auslastung = zip(alt.kerne, neu.kerne).map { $1.auslastung(seit: $0) }
        bilanz.zaehle(posten.values, ueber: dauer, um: .now)
        if bilanzGesichert.timeIntervalSinceNow < -60 { sichereBilanz() }
        return Stand(auslastung: auslastung, sparkerne: KernTakte.sparkerne, posten: Array(posten.values), ausgelagertGB: Rechner.ausgelagertGB(), speicherIstKnapp: Rechner.speicherIstKnapp(), heute: bilanz.kernsekunden)
    }

    /// Eine Shell dazwischen sagt nichts. Gesucht ist das Programm, das sie aufgerufen hat.
    private func starter(_ prozess: Prozess, _ programm: Programm, _ prozesse: [Int: Prozess], _ ids: [Int: Posten.ID]) -> Programm? {
        var pid = prozess.elternPID
        // Wiederverwendete PIDs können einen Kreis bilden, deshalb die Grenze.
        for _ in 0..<40 {
            guard let id = ids[pid], let eltern = prozesse[pid], !eltern.istUrsprung else { return nil }
            if id.programm != programm, id.programm != .befehlszeile { return id.programm }
            pid = eltern.elternPID
        }
        return nil
    }

    func beginne(mit dauerhafte: Set<Posten.ID>) {
        raeumeAuf()
        bilanz = UserDefaults.standard.lies("bilanz") ?? bilanz
        guard !dauerhafte.isEmpty else { return }
        seit = Ausweis.jetzt
        anordnungen = dauerhafte
        merkeHinten()
    }

    /// Ohne die App könnte niemand mehr sehen, was hinten ansteht, also darf vorher alles wieder vor.
    func beende() {
        sichereBilanz()
        lassAlleVor()
    }

    private func sichereBilanz() {
        UserDefaults.standard.schreibe(bilanz, "bilanz")
        bilanzGesichert = .now
    }

    func schickeNachHinten(_ posten: [Posten]) {
        if anordnungen.isEmpty {
            seit = Ausweis.jetzt
            verbuende = []
        }
        for eintrag in posten where eintrag.istAngreifbar {
            anordnungen.insert(eintrag.id)
            for ausweis in eintrag.eigene where hinten[ausweis] == nil { stelleNachHinten(ausweis, wegen: eintrag.id) }
        }
        merkeHinten()
    }

    func lassVor(_ aufgehoben: Set<Posten.ID>) {
        guard !aufgehoben.isDisjoint(with: anordnungen) else { return }
        anordnungen.subtract(aufgehoben)
        let freie = hinten.filter { !anordnungen.contains($0.value) }.keys
        freie.forEach { hinten[$0] = nil }
        loese(Set(freie))
        merkeHinten()
    }

    /// Löst auch geerbte Bremsen. Trifft das einen Prozess mitten im Start, geht es verloren, deshalb mehrmals.
    private func loese(_ bekannte: Set<Ausweis>) {
        var alle = bekannte
        for runde in 0..<6 {
            if runde > 0 { usleep(50_000) }
            // Gehört ein Erbe doch zu einer anderen Anordnung, stellt ihn die nächste Messung wieder nach hinten.
            alle.formUnion(erben())
            alle.forEach { $0.stelle(hinten: false) }
        }
    }

    func lassAlleVor() { lassVor(anordnungen) }

    /// Was schon vor der Anordnung lief oder von woanders stammt, hat jemand anders gebremst.
    private func erben() -> Set<Ausweis> {
        Ausweis.gebremste().subtracting(hinten.keys).filter { $0.start >= seit && $0.verbund.map(verbuende.contains) == true }
    }

    private func setzeDurch(_ prozesse: [Int: Prozess], _ ids: [Int: Posten.ID], _ ausweise: [Int: Ausweis]) {
        guard !anordnungen.isEmpty else { return }
        let lebende = Set(ausweise.values)
        hinten = hinten.filter { lebende.contains($0.key) }
        // Traf die Bremse einen Prozess mitten im Start, ging sie verloren.
        Set(hinten.keys).subtracting(Ausweis.gebremste()).forEach { $0.stelle(hinten: true) }
        for (pid, ausweis) in ausweise where hinten[ausweis] == nil && ids[pid]?.gruppe != .macos && ausweis.pid != getpid() {
            var ahn: Int? = pid
            // Wiederverwendete PIDs können einen Kreis bilden, deshalb die Grenze.
            for _ in 0..<40 {
                guard let hier = ahn, let id = ids[hier] else { break }
                if anordnungen.contains(id) {
                    stelleNachHinten(ausweis, wegen: id)
                    break
                }
                ahn = prozesse[hier]?.elternPID
            }
        }
        // Wessen Elternprozess schon weg ist, der ist nur noch an der geerbten Bremse zu erkennen.
        for ausweis in erben() {
            let gruppe = ids[Int(ausweis.pid)]?.gruppe
            hinten[ausweis] = anordnungen.first { $0.gruppe == gruppe } ?? anordnungen.first
        }
        merkeHinten()
    }

    private func stelleNachHinten(_ ausweis: Ausweis, wegen anordnung: Posten.ID) {
        ausweis.stelle(hinten: true)
        hinten[ausweis] = anordnung
        if let verbund = ausweis.verbund { verbuende.insert(verbund) }
    }

    // Stürzt die App ab, bliebe sonst alles hinten stehen. Der nächste Start räumt damit auf.
    private static let merkzettel = "hinten", beginn = "hintenSeit", herkunft = "hintenVerbund"
    private var gemerkt: [[String]] = []

    private func merkeHinten() {
        let gebremste = hinten.keys.map { "\($0.pid) \($0.start)" }.sorted(), woher = verbuende.map(String.init).sorted()
        guard gemerkt != [[String(seit)], gebremste, woher] else { return }
        gemerkt = [[String(seit)], gebremste, woher]
        UserDefaults.standard.set(gebremste, forKey: Self.merkzettel)
        UserDefaults.standard.set(String(seit), forKey: Self.beginn)
        UserDefaults.standard.set(woher, forKey: Self.herkunft)
        UserDefaults.standard.sichere()
    }

    func raeumeAuf() {
        let gebliebene = (UserDefaults.standard.stringArray(forKey: Self.merkzettel) ?? []).compactMap { zeile -> Ausweis? in
            let teile = zeile.split(separator: " ")
            guard teile.count == 2, let pid = Int32(teile[0]), let start = UInt64(teile[1]) else { return nil }
            return Ausweis(pid: pid, start: start)
        }
        // Ein Neustart des Rechners hebt jede Bremse auf. Was danach gebremst ist, geht diese App nichts an.
        guard !gebliebene.isEmpty, let beginn = UserDefaults.standard.string(forKey: Self.beginn).flatMap(UInt64.init), beginn > Ausweis.systemstart else { return merkeHinten() }
        seit = beginn
        verbuende = Set((UserDefaults.standard.stringArray(forKey: Self.herkunft) ?? []).compactMap(UInt64.init))
        loese(Set(gebliebene))
        merkeHinten()
    }

    /// Fast alle Ordner sind bei jeder Messung dieselben, und einen Pfad zu deuten dauert lange.
    private func arbeitsort(_ pfad: String) -> Arbeitsort? {
        if let schon = orte[pfad] { return schon }
        if orte.count >= 1000 { orte = [:] }
        let neu = Arbeitsort(pfad, home: NSHomeDirectory())
        orte[pfad] = .some(neu)
        return neu
    }

}

extension UserDefaults {
    func lies<Wert: Decodable>(_ name: String) -> Wert? { data(forKey: name).flatMap { try? JSONDecoder().decode(Wert.self, from: $0) } }
    func schreibe(_ wert: some Encodable, _ name: String) { set(try? JSONEncoder().encode(wert), forKey: name) }

    /// Linux schreibt Einstellungen erst auf Zuruf in die Datei. Nach einem Absturz fehlten sie sonst.
    func sichere() {
        #if os(Linux)
        synchronize()
        #endif
    }
}
