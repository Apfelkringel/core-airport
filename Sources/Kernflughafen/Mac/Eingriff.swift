import AppKit
import Darwin
import Flughafen

extension Ausweis {
    init?(pid: Int) {
        guard let info = Self.info(pid_t(pid)) else { return nil }
        self.init(info)
    }

    private init(_ info: proc_bsdinfo) {
        self.init(pid: pid_t(info.pbi_pid), start: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec)
    }

    private static func info(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let groesse = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, groesse) == groesse && info.pbi_uid == getuid() ? info : nil
    }

    private static func allePIDs() -> ArraySlice<pid_t> {
        // Etwas Luft für Prozesse, die zwischen den beiden Aufrufen starten.
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 200)
        let anzahl = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return pids.prefix(max(0, Int(anzahl)))
    }

    /// Alle Prozesse dieses Benutzers, die jemand von außen nach hinten gestellt hat, samt denen, die es geerbt haben.
    static func gebremste() -> Set<Ausweis> {
        Set(allePIDs().compactMap(info).filter { $0.pbi_flags & UInt32(PROC_FLAG_EXT_DARWINBG) != 0 }.map(Ausweis.init))
    }

    /// macOS führt alles, was aus derselben App oder demselben Hintergrunddienst stammt, unter einer Nummer, auch wenn der Elternprozess längst weg ist.
    /// `PROC_PIDCOALITIONINFO` fehlt in den öffentlichen Kopfdateien.
    var verbund: UInt64? {
        var nummern = [UInt64](repeating: 0, count: 5)
        let groesse = Int32(nummern.count * MemoryLayout<UInt64>.stride)
        return proc_pidinfo(pid, 20, 0, &nummern, groesse) == groesse ? nummern[0] : nil
    }

    static var jetzt: UInt64 { UInt64(Date.now.timeIntervalSince1970 * 1_000_000) }

    static var systemstart: UInt64 {
        var zeit = timeval(), groesse = MemoryLayout<timeval>.size
        return sysctlbyname("kern.boottime", &zeit, &groesse, nil, 0) == 0 ? UInt64(zeit.tv_sec) * 1_000_000 : .max
    }

    var gilt: Bool { Ausweis(pid: Int(pid)) == self }

    var beginn: Date { Date(timeIntervalSince1970: Double(start) / 1_000_000) }

    private struct Verbrauch {
        let speicherGB: Double
        let kinderzeit: Double
    }

    private static let sekundenJeTakt: Double = {
        var basis = mach_timebase_info_data_t()
        mach_timebase_info(&basis)
        return Double(basis.numer) / Double(basis.denom) / 1_000_000_000
    }()

    private static func verbrauch(_ pid: pid_t) -> Verbrauch? {
        var info = rusage_info_v4()
        let ergebnis = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return ergebnis == 0 ? Verbrauch(speicherGB: Double(info.ri_phys_footprint) / 1_073_741_824,
                                         kinderzeit: Double(info.ri_child_user_time + info.ri_child_system_time) * sekundenJeTakt) : nil
    }

    var speicherGB: Double? { Self.verbrauch(pid)?.speicherGB }

    static func kinderzeiten() -> [Int: Double] {
        allePIDs().reduce(into: [:]) { $0[Int($1)] = verbrauch($1)?.kinderzeit }
    }

    var arbeitsordner: String? {
        var info = proc_vnodepathinfo()
        let groesse = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, groesse) == groesse else { return nil }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// Hinten rechnet ein Prozess nur auf den Sparkernen. Was er danach startet, erbt das.
    func stelle(hinten: Bool) {
        guard gilt else { return }
        setpriority(PRIO_DARWIN_PROCESS, id_t(pid), hinten ? PRIO_DARWIN_BG : 0)
    }
}

extension Posten {
    @MainActor func beende(_ prozesse: Set<Ausweis>, sofort: Bool) {
        let gueltige = prozesse.filter(\.gilt)
        let apps = gueltige.compactMap { NSRunningApplication(processIdentifier: $0.pid) }.filter { $0.activationPolicy == .regular }
        if sofort || apps.isEmpty || id.gruppe == .geister {
            gueltige.forEach { kill($0.pid, sofort ? SIGKILL : SIGTERM) }
        } else {
            apps.forEach { $0.terminate() }
        }
    }
}
