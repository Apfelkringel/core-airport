import AppKit
import Darwin
import Flughafen

/// Was macOS in einem Augenblick über alle Prozesse sagt.
struct Aufnahme {
    let prozesse: [Int: Prozess]
    let ausweise: [Int: Ausweis]
    /// Muss vor den Prozessen gelesen sein, siehe `Zeitbuch`.
    let kinderzeiten: [Int: Double]
}

struct Rechner {
    /// Was sich an einem Prozess selten ändert. Das alles jedes Mal neu zu lesen, kostete ein Vielfaches.
    private struct Steckbrief {
        let start: UInt64, fassung: Int32
        let befehl: Befehl
        let programm: Programm?
        /// Kurz nach dem Start geben sich manche Prozesse noch einen anderen Namen.
        let istFest: Bool
        var takte: UInt64 = 0
        var verbrauch: Prozesstafel.Verbrauch?
        var arbeitsordner: String?
    }

    private let tafel = Prozesstafel()
    private var steckbriefe: [Int: Steckbrief] = [:]
    private var programme: [String: Programm] = [:]
    private var eltern: [Int: Int] = [:]
    private var runde = 0

    /// Eltern laufen länger als ihre Kinder und kommen vor ihnen an die Reihe. Damit sind auch die Zeiten der Kinder zuerst gelesen, siehe `Zeitbuch`.
    mutating func nimmAuf() -> Aufnahme? {
        runde += 1
        let alle = tafel.alle().sorted { $0.start < $1.start }
        var neue: [Int: Steckbrief] = [:], prozesse: [Int: Prozess] = [:], ausweise: [Int: Ausweis] = [:], kinderzeiten: [Int: Double] = [:]
        var fremde: [Prozesstafel.Eintrag] = []
        // Endet ein Kind, wächst die Kinderzeit des Elternprozesses, auch wenn der selbst nichts tut.
        let frueher = eltern
        eltern = Dictionary(alle.map { (Int($0.pid), $0.elternPID) }) { $1 }
        let verlassene = Set(frueher.filter { eltern[$0.key] == nil }.values)
        for eintrag in alle {
            let pid = Int(eintrag.pid)
            guard !eintrag.istBeendet else {
                prozesse[pid] = Self.beendet(eintrag)
                continue
            }
            guard eintrag.istEigener, let zaehler = tafel.zaehler(eintrag.pid) else {
                fremde.append(eintrag)
                continue
            }
            // Wer seit dem letzten Mal nicht gerechnet hat, kann auch nichts geändert haben. Reihum wird trotzdem nachgesehen.
            let istDran = runde % 16 == pid % 16
            if let schon = steckbriefe[pid], schon.start == eintrag.start, schon.takte == zaehler.takte, schon.istFest, !istDran, !verlassene.contains(pid) {
                neue[pid] = schon
            } else {
                guard var steckbrief = steckbrief(eintrag, erneut: istDran, befehl: { [tafel] in tafel.befehl(eintrag.pid) }) else { continue }
                steckbrief.takte = zaehler.takte
                steckbrief.verbrauch = tafel.verbrauch(eintrag.pid)
                steckbrief.arbeitsordner = tafel.arbeitsordner(eintrag.pid)
                neue[pid] = steckbrief
            }
            let steckbrief = neue[pid]!
            // Der Faden, der hier gerade zählt, zählt nicht mit.
            let rechnende = zaehler.rechnendeFaeden - (eintrag.pid == getpid() ? 1 : 0)
            prozesse[pid] = Prozess(pid: pid, elternPID: eintrag.elternPID, willRechnen: rechnende > 0 && !eintrag.istAngehalten, istBeendet: false,
                                    rechenzeit: Double(zaehler.takte) * Prozesstafel.sekundenJeTakt, speicherGB: steckbrief.verbrauch?.speicherGB ?? 0, befehl: steckbrief.befehl)
            ausweise[pid] = Ausweis(pid: eintrag.pid, start: eintrag.start)
            kinderzeiten[pid] = steckbrief.verbrauch?.kinderzeit
        }

        // Fremde alle zugleich nachlesen, denn schon ein einziger Befehl macht die ganze Auskunft teurer.
        let sindDran = runde % 16 == 0
        let mitBefehl = sindDran || fremde.contains { fremder in
            guard let schon = steckbriefe[Int(fremder.pid)] else { return true }
            return !schon.istFest || schon.fassung != tafel.fassung(fremder.pid)
        }
        guard let auskunft = Self.frage(nach: fremde.map(\.pid), mitBefehl: mitBefehl) else { return nil }
        for eintrag in fremde {
            let pid = Int(eintrag.pid)
            guard let fremder = auskunft[eintrag.pid] else { continue }
            // Zwischen der Liste und dieser Auskunft kann einer enden, auch ein eigener.
            guard !fremder.istBeendet else {
                prozesse[pid] = Self.beendet(eintrag)
                continue
            }
            guard let steckbrief = steckbrief(eintrag, erneut: sindDran, befehl: { fremder.befehl }) else { continue }
            neue[pid] = steckbrief
            prozesse[pid] = Prozess(pid: pid, elternPID: eintrag.elternPID, willRechnen: fremder.willRechnen, istBeendet: false,
                                    rechenzeit: fremder.rechenzeit, speicherGB: fremder.speicherGB, befehl: steckbrief.befehl)
        }
        steckbriefe = neue
        return Aufnahme(prozesse: prozesse, ausweise: ausweise, kinderzeiten: kinderzeiten)
    }

    private static func beendet(_ eintrag: Prozesstafel.Eintrag) -> Prozess {
        Prozess(pid: Int(eintrag.pid), elternPID: eintrag.elternPID, willRechnen: false, istBeendet: true, rechenzeit: 0, speicherGB: 0, befehl: Befehl(""))
    }

    func programm(_ prozess: Prozess) -> Programm? { steckbriefe[prozess.pid]?.programm }
    func arbeitsordner(_ ausweis: Ausweis) -> String? { steckbriefe[Int(ausweis.pid)]?.arbeitsordner }

    private mutating func steckbrief(_ eintrag: Prozesstafel.Eintrag, erneut: Bool, befehl: () -> String?) -> Steckbrief? {
        guard let fassung = tafel.fassung(eintrag.pid) else { return nil }
        if let schon = steckbriefe[Int(eintrag.pid)], schon.fassung == fassung, schon.istFest, !erneut { return schon }
        let befehl = befehl()
        return Steckbrief(start: eintrag.start, fassung: fassung, befehl: Befehl(befehl ?? ""), programm: tafel.pfad(eintrag.pid).map { programm(pfad: $0) },
                          istFest: befehl != nil && Ausweis.jetzt > eintrag.start + 5_000_000)
    }

    private mutating func programm(pfad: String) -> Programm {
        if let schon = programme[pfad] { return schon }
        if programme.count >= 1000 { programme = [:] }
        let neu = Programm(pfad: pfad)
        programme[pfad] = neu
        return neu
    }

    private struct Fremder {
        let willRechnen: Bool, istBeendet: Bool
        let rechenzeit: Double
        let speicherGB: Double
        let befehl: String?
    }

    /// `ps` darf als Systemprogramm auch fremde Prozesse lesen, diese App selbst dürfte es nicht.
    private static func frage(nach pids: [pid_t], mitBefehl: Bool) -> [pid_t: Fremder]? {
        let ps = Process(), rohr = Pipe()
        ps.executableURL = URL(filePath: "/bin/ps")
        ps.arguments = ["-o", "pid=,stat=,time=,rss=" + (mitBefehl ? ",command=" : ""), "-p", pids.map(String.init).joined(separator: ",")]
        ps.environment = ["LC_ALL": "C"]
        ps.standardOutput = rohr
        ps.qualityOfService = .userInitiated
        guard (try? ps.run()) != nil else { return nil }
        let ausgabe = rohr.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()

        let fremde = ausgabe.split(separator: UInt8(ascii: "\n")).reduce(into: [pid_t: Fremder]()) { fremde, zeile in
            let felder = String(decoding: zeile, as: UTF8.self).split(separator: " ", maxSplits: 4)
            guard felder.count >= 4, let pid = pid_t(felder[0]) else { return }
            let zeit = felder[2].split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
            fremde[pid] = Fremder(willRechnen: felder[1].hasPrefix("R"), istBeendet: felder[1].hasPrefix("Z"), rechenzeit: zeit,
                                  speicherGB: (Double(felder[3]) ?? 0) / 1_048_576, befehl: felder.count > 4 ? String(felder[4]) : nil)
        }
        return fremde.isEmpty ? nil : fremde
    }

    /// 1 heißt genug, 2 knapp, 4 kritisch. Danach färbt auch die Aktivitätsanzeige ihren Speicherdruck.
    static func speicherIstKnapp() -> Bool {
        var stufe: Int32 = 0, groesse = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &stufe, &groesse, nil, 0) == 0 && stufe >= 2
    }

    static let lagertAufPlatte = true

    static func ausgelagertGB() -> Double {
        var swap = xsw_usage(), groesse = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &groesse, nil, 0) == 0 else { return 0 }
        return Double(swap.xsu_used) / 1_073_741_824
    }

    /// Sekunden seit der letzten Eingabe mit Maus oder Tastatur.
    static var ruhe: Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
}

struct KernTakte {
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
