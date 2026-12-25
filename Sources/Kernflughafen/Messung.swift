import Darwin
import Flughafen
import Foundation

actor Messung {
    private struct Zaehler {
        let uhrzeit: TimeInterval
        let kerne: [KernTakte]
    }

    private var vorher: Zaehler?
    private var zeitbuch = Zeitbuch()
    private var programme: [String: Programm] = [:]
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
    /// Das Lesen von `ps` blockiert und soll keinen der gemeinsamen Threads belegen.
    private let warteschlange = DispatchSerialQueue(label: "local.kernflughafen.messung", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { warteschlange.asUnownedSerialExecutor() }

    func messen() -> Stand? {
        let kinderzeiten = Ausweis.kinderzeiten()
        guard let prozesse = Self.alleProzesse() else { return nil }
        let ausweise = prozesse.keys.reduce(into: [Int: Ausweis]()) { $0[$1] = Ausweis(pid: $1) }
        let jetzt = Zaehler(uhrzeit: ProcessInfo.processInfo.systemUptime, kerne: KernTakte.lesen())
        let verbrauch = zeitbuch.verbrauch(bis: prozesse.mapValues {
            Rechenzeit(elternPID: $0.elternPID, eigene: $0.rechenzeit, kinder: kinderzeiten[$0.pid], istBeendet: $0.istBeendet)
        })
        defer { vorher = jetzt }
        return vorher.flatMap { stand(von: $0, bis: jetzt, prozesse, ausweise, verbrauch) }
    }

    private func stand(von alt: Zaehler, bis neu: Zaehler, _ prozesse: [Int: Prozess], _ ausweise: [Int: Ausweis], _ verbrauch: [Int: Double]) -> Stand? {
        let dauer = neu.uhrzeit - alt.uhrzeit
        guard dauer > 0, dauer < Self.laengsterAbschnitt else { return nil }
        let ordner = ausweise.compactMapValues(\.arbeitsordner)
        var orte = ordner.compactMapValues(arbeitsort)
        vorhaben.vereinheitliche(&orte)
        var zuordnung = Zuordnung(prozesse, orte: orte, programme: prozesse.compactMapValues { programm($0.pid) })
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
            eintrag.speicherGB += ausweis.flatMap { Ausweis.verbrauch($0.pid)?.speicherGB } ?? prozess.speicherGB
            if let ausweis, ausweis.pid != getpid() {
                let start = Date(timeIntervalSince1970: Double(ausweis.start) / 1_000_000)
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
        return Stand(auslastung: auslastung, sparkerne: KernTakte.sparkerne, posten: Array(posten.values), ausgelagertGB: Self.ausgelagertGB(), speicherIstKnapp: Self.speicherIstKnapp(), heute: bilanz.kernsekunden)
    }

    /// Eine Shell dazwischen sagt nichts. Gesucht ist das Programm, das sie aufgerufen hat.
    private func starter(_ prozess: Prozess, _ programm: Programm, _ prozesse: [Int: Prozess], _ ids: [Int: Posten.ID]) -> Programm? {
        var pid = prozess.elternPID
        // Wiederverwendete PIDs können einen Kreis bilden, deshalb die Grenze.
        for _ in 0..<40 where pid > 1 {
            guard let id = ids[pid], let eltern = prozesse[pid] else { return nil }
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
        for runde in 0..<6 {
            if runde > 0 { usleep(50_000) }
            // Gehört ein Erbe doch zu einer anderen Anordnung, stellt ihn die nächste Messung wieder nach hinten.
            bekannte.union(erben()).forEach { $0.stelle(hinten: false) }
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

    private func merkeHinten() {
        UserDefaults.standard.set(hinten.keys.map { "\($0.pid) \($0.start)" }, forKey: Self.merkzettel)
        UserDefaults.standard.set(String(seit), forKey: Self.beginn)
        UserDefaults.standard.set(verbuende.map(String.init), forKey: Self.herkunft)
    }

    func raeumeAuf() {
        let gebliebene = (UserDefaults.standard.stringArray(forKey: Self.merkzettel) ?? []).compactMap { zeile -> Ausweis? in
            let teile = zeile.split(separator: " ")
            guard teile.count == 2, let pid = Int32(teile[0]), let start = UInt64(teile[1]) else { return nil }
            return Ausweis(pid: pid, start: start)
        }
        // Ein Neustart des Macs hebt jede Bremse auf. Was danach gebremst ist, geht diese App nichts an.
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

    private func programm(_ pid: Int) -> Programm? {
        var puffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let laenge = proc_pidpath(pid_t(pid), &puffer, UInt32(puffer.count))
        guard laenge > 0 else { return nil }
        let pfad = String(decoding: puffer.prefix(Int(laenge)), as: UTF8.self)
        if let schon = programme[pfad] { return schon }
        if programme.count >= 1000 { programme = [:] }
        let neu = Programm(pfad: pfad)
        programme[pfad] = neu
        return neu
    }

    /// `ps` darf als Systemprogramm auch fremde Prozesse lesen, diese App selbst dürfte es nicht.
    private static func alleProzesse() -> [Int: Prozess]? {
        let ps = Process(), rohr = Pipe()
        ps.executableURL = URL(filePath: "/bin/ps")
        ps.arguments = ["axo", "pid=,ppid=,stat=,time=,rss=,command="]
        ps.environment = ["LC_ALL": "C"]
        ps.standardOutput = rohr
        ps.qualityOfService = .userInitiated
        guard (try? ps.run()) != nil else { return nil }
        let ausgabe = rohr.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()

        var prozesse: [Int: Prozess] = [:]
        for zeile in ausgabe.split(separator: UInt8(ascii: "\n")) {
            guard let prozess = Prozess(zeile: String(decoding: zeile, as: UTF8.self)[...]),
                  prozess.pid != Int(ps.processIdentifier) else { continue }
            prozesse[prozess.pid] = prozess
        }
        return prozesse.isEmpty ? nil : prozesse
    }

    /// 1 heißt genug, 2 knapp, 4 kritisch. Danach färbt auch die Aktivitätsanzeige ihren Speicherdruck.
    private static func speicherIstKnapp() -> Bool {
        var stufe: Int32 = 0, groesse = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &stufe, &groesse, nil, 0) == 0 && stufe >= 2
    }

    private static func ausgelagertGB() -> Double {
        var swap = xsw_usage(), groesse = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &groesse, nil, 0) == 0 else { return 0 }
        return Double(swap.xsu_used) / 1_073_741_824
    }
}

private struct KernTakte {
    let takte: [UInt32]

    /// macOS zählt die Sparkerne zuerst. Intel-Macs haben keine.
    static let sparkerne: Int = {
        var anzahl: Int32 = 0, groesse = MemoryLayout<Int32>.size
        return sysctlbyname("hw.perflevel1.logicalcpu", &anzahl, &groesse, nil, 0) == 0 ? Int(anzahl) : 0
    }()

    func auslastung(seit alt: KernTakte) -> Double {
        // `&-`, weil die Zähler überlaufen und von vorn beginnen.
        let zuwachs = zip(takte, alt.takte).map { Double($0 &- $1) }
        let gesamt = zuwachs.reduce(0, +)
        return gesamt > 0 ? 1 - zuwachs[Int(CPU_STATE_IDLE)] / gesamt : 0
    }

    static func lesen() -> [KernTakte] {
        var anzahl: natural_t = 0, info: processor_info_array_t?, laenge: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &anzahl, &info, &laenge) == KERN_SUCCESS, let info else { return [] }
        defer {
            let bytes = vm_size_t(Int(laenge) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), bytes)
        }
        let jeKern = Int(CPU_STATE_MAX)
        return (0..<Int(anzahl)).map { kern in
            KernTakte(takte: (0..<jeKern).map { UInt32(bitPattern: info[kern * jeKern + $0]) })
        }
    }
}

extension UserDefaults {
    func lies<Wert: Decodable>(_ name: String) -> Wert? { data(forKey: name).flatMap { try? JSONDecoder().decode(Wert.self, from: $0) } }
    func schreibe(_ wert: some Encodable, _ name: String) { set(try? JSONEncoder().encode(wert), forKey: name) }
}
