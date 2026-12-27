import Darwin

/// Was macOS jedem Programm ohne Umweg über `ps` sagt. Zeiten und Befehlszeilen gibt es so nur von eigenen Prozessen.
final class Prozesstafel {
    struct Eintrag {
        let pid: pid_t
        let elternPID: Int
        let start: UInt64
        let istEigener: Bool, istBeendet: Bool, istAngehalten: Bool
    }

    struct Zaehler {
        let takte: UInt64
        let rechnendeFaeden: Int
    }

    struct Verbrauch {
        let speicherGB: Double
        let kinderzeit: Double
    }

    private let puffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16)

    deinit { puffer.deallocate() }

    func alle() -> [Eintrag] {
        var frage = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], bytes = 0
        guard sysctl(&frage, 3, nil, &bytes, nil, 0) == 0 else { return [] }
        // Etwas Luft für Prozesse, die zwischen den beiden Aufrufen starten.
        var zeilen = [kinfo_proc](repeating: kinfo_proc(), count: bytes / MemoryLayout<kinfo_proc>.stride + 200)
        bytes = zeilen.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&frage, 3, &zeilen, &bytes, nil, 0) == 0 else { return [] }
        let ich = getuid()
        // Nummer 0 ist der Kern von macOS selbst, den auch `ps` nicht nennt.
        return zeilen.prefix(bytes / MemoryLayout<kinfo_proc>.stride).filter { $0.kp_proc.p_pid > 0 }.map { zeile in
            let beginn = zeile.kp_proc.p_un.__p_starttime, lage = Int32(zeile.kp_proc.p_stat)
            return Eintrag(pid: zeile.kp_proc.p_pid, elternPID: Int(zeile.kp_eproc.e_ppid), start: UInt64(beginn.tv_sec) * 1_000_000 + UInt64(beginn.tv_usec),
                           istEigener: zeile.kp_eproc.e_ucred.cr_uid == ich, istBeendet: lage == SZOMB, istAngehalten: lage == SSTOP)
        }
    }

    func zaehler(_ pid: pid_t) -> Zaehler? {
        var info = proc_taskinfo()
        let groesse = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, groesse) == groesse else { return nil }
        return Zaehler(takte: info.pti_total_user + info.pti_total_system, rechnendeFaeden: Int(info.pti_numrunning))
    }

    func verbrauch(_ pid: pid_t) -> Verbrauch? {
        var info = rusage_info_v4()
        let ergebnis = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return ergebnis == 0 ? Verbrauch(speicherGB: Double(info.ri_phys_footprint) / 1_073_741_824,
                                         kinderzeit: Double(info.ri_child_user_time + info.ri_child_system_time) * Self.sekundenJeTakt) : nil
    }

    func arbeitsordner(_ pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let groesse = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, groesse) == groesse else { return nil }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// Wechselt, wenn ein Prozess ein anderes Programm lädt. `PROC_PIDUNIQIDENTIFIERINFO` fehlt in den öffentlichen Kopfdateien.
    func fassung(_ pid: pid_t) -> Int32? {
        let bytes = Int32(56)
        guard proc_pidinfo(pid, 17, 0, puffer.baseAddress, bytes) == bytes else { return nil }
        return puffer.load(fromByteOffset: 32, as: Int32.self)
    }

    func pfad(_ pid: pid_t) -> String? {
        let laenge = proc_pidpath(pid, puffer.baseAddress, UInt32(4 * MAXPATHLEN))
        return laenge > 0 ? String(decoding: puffer[..<Int(laenge)], as: UTF8.self) : nil
    }

    /// Mit Leerzeichen zwischen den Argumenten, wie `ps` ihn zeigt.
    func befehl(_ pid: pid_t) -> String? {
        var frage = [CTL_KERN, KERN_PROCARGS2, pid], bytes = puffer.count
        guard sysctl(&frage, 3, puffer.baseAddress, &bytes, nil, 0) == 0, bytes > 4 else { return nil }
        // Vorn steht die Zahl der Argumente, dann der Pfad des Programms, mit Nullen aufgefüllt.
        var offen = Int(puffer.load(as: Int32.self))
        var zeile = puffer[4..<bytes].drop { $0 != 0 }.drop { $0 == 0 }
        var befehl: [UInt8] = []
        while offen > 0, !zeile.isEmpty {
            let argument = zeile.prefix { $0 != 0 }
            for zeichen in argument {
                if zeichen < 32 || zeichen == 127 { befehl += Self.oktal(zeichen) } else { befehl.append(zeichen) }
            }
            offen -= 1
            if offen > 0 { befehl.append(UInt8(ascii: " ")) }
            zeile = zeile.dropFirst(argument.count + 1)
        }
        return String(decoding: befehl, as: UTF8.self)
    }

    /// Ein Zeilenumbruch in einem Argument darf nicht aussehen wie das Ende eines Wortes.
    private static func oktal(_ zeichen: UInt8) -> [UInt8] { [UInt8(ascii: "\\")] + [6, 3, 0].map { UInt8(ascii: "0") + zeichen >> $0 & 7 } }

    static let sekundenJeTakt: Double = {
        var basis = mach_timebase_info_data_t()
        mach_timebase_info(&basis)
        return Double(basis.numer) / Double(basis.denom) / 1_000_000_000
    }()
}
