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
    private var programme: [String: Programm] = [:]

    func nimmAuf() -> Aufnahme? {
        let kinderzeiten = Ausweis.kinderzeiten()
        guard let prozesse = Self.alleProzesse() else { return nil }
        return Aufnahme(prozesse: prozesse, ausweise: prozesse.keys.reduce(into: [:]) { $0[$1] = Ausweis(pid: $1) }, kinderzeiten: kinderzeiten)
    }

    mutating func programm(_ prozess: Prozess) -> Programm? {
        var puffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let laenge = proc_pidpath(pid_t(prozess.pid), &puffer, UInt32(puffer.count))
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
