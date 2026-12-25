import Flughafen
import Foundation

/// Linux zählt den Start eines Prozesses ab dem Systemstart. Erst mit einer Kennung für den Systemstart bleibt der Ausweis einmalig.
extension Ausweis {
    private static let systemlauf = Prozessdateien().text("/proc/sys/kernel/random/boot_id") ?? ""
    static let systemstart = pruefzahl(systemlauf) << 46

    /// Auf ganze Takte abgerundet wie jeder Start. Sonst läge, was gleich danach startet, scheinbar davor.
    static var jetzt: UInt64 { zeitpunkt(UInt64(Rechner.laufzeit * Zustand.takteJeSekunde)) }

    init(_ pid: Int, _ zustand: Zustand) { self.init(pid: pid_t(pid), start: Self.zeitpunkt(zustand.start)) }

    private static func zeitpunkt(_ takte: UInt64) -> UInt64 { systemstart | takte * UInt64(1_000_000 / Zustand.takteJeSekunde) }

    /// Nur Prozesse dieses Benutzers.
    private init?(_ pid: Int, _ dateien: Prozessdateien) {
        guard let zustand = dateien.zustand(pid), !zustand.istBeendet, dateien.nutzer(pid) == getuid() else { return nil }
        self.init(pid, zustand)
    }

    var gilt: Bool { Ausweis(Int(pid), Prozessdateien()) == self }

    private static let nullpunkt = Date.now.addingTimeInterval(-Rechner.laufzeit)
    var beginn: Date { Self.nullpunkt.addingTimeInterval(Double(start - Self.systemstart) / 1_000_000) }

    var arbeitsordner: String? { Prozessdateien.ziel("/proc/\(pid)/cwd") }

    /// Steht unter Linux schon beim Prozess.
    var speicherGB: Double? { nil }

    /// Alle Prozesse dieses Benutzers, die nur hinten rechnen dürfen, samt denen, die es geerbt haben.
    static func gebremste() -> Set<Ausweis> {
        let dateien = Prozessdateien()
        return Set(Prozessdateien.nummern(in: "/proc").lazy.filter { Kernmaske(faden: Int32($0)) == .hinten }.compactMap { Ausweis($0, dateien) })
    }

    /// Alles, was aus derselben App oder demselben Hintergrunddienst stammt, steht in derselben Gruppe, auch wenn der Elternprozess längst weg ist.
    var verbund: UInt64? { Prozessdateien().text("/proc/\(pid)/cgroup").map { Self.pruefzahl(Self.systemlauf + $0) } }

    /// FNV-1a. `Hasher` rechnet nach jedem Start der App anders.
    private static func pruefzahl(_ text: String) -> UInt64 { text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 } }

    /// Hinten rechnet ein Prozess nur auf den Sparkernen. Was er danach startet, erbt das.
    func stelle(hinten: Bool) {
        guard gilt else { return }
        let von = hinten ? Kernmaske.alle : .hinten, nach = hinten ? Kernmaske.hinten : .alle
        // Linux kennt das nur je Faden. Während die einen umziehen, können andere neue starten.
        for _ in 0..<5 {
            let offene = Prozessdateien.nummern(in: "/proc/\(pid)/task").map(Int32.init).filter { Kernmaske(faden: $0) == von }
            if offene.isEmpty { return }
            offene.forEach(nach.setze)
        }
    }
}

extension Posten {
    @MainActor func beende(_ prozesse: Set<Ausweis>, sofort: Bool) {
        let dateien = Prozessdateien(), gueltige = prozesse.filter(\.gilt), pids = Set(gueltige.map { Int($0.pid) })
        for ausweis in gueltige {
            // Eine App räumt ihre Hilfsprozesse selbst auf. Verschwinden die zuerst, hält sie das für einen Absturz.
            if !sofort, id.programm.istApp, id.gruppe != .geister, let eltern = dateien.zustand(Int(ausweis.pid))?.elternPID, pids.contains(eltern) { continue }
            kill(ausweis.pid, sofort ? SIGKILL : SIGTERM)
        }
    }
}
