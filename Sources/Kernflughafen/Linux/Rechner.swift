import Flughafen
import Foundation
import Gtk

/// Was Linux in einem Augenblick über alle Prozesse sagt.
struct Aufnahme {
    let prozesse: [Int: Prozess]
    let ausweise: [Int: Ausweis]
    let kinderzeiten: [Int: Double]
}

struct Rechner {
    /// Was sich an einem Prozess kaum ändert. Das alles jedes Mal neu zu lesen, kostete das Vierfache.
    private struct Steckbrief {
        let start: UInt64, kennung: SIMD2<UInt64>
        /// Sekunden seit dem Systemstart.
        let gelesen: Double
        let befehl: Befehl
        let programm: Programm
        let app: Apps.App?
        let istEigener: Bool, istSystem: Bool, istUrsprung: Bool
        var speicherGB = 0.0
        /// Weit weg von jeder echten Zahl, damit der Speicher gleich beim ersten Mal gelesen wird.
        var seiten = -1000
        var takte = 0
        var wollteRechnen = false

        /// Gleich nach dem Start wechselt ein Prozess oft noch Programm und Gruppe.
        func gilt(_ zustand: Zustand) -> Bool {
            zustand.start == start && zustand.kennung == kennung && gelesen - Double(start) / Zustand.takteJeSekunde > 5
        }
    }

    private let dateien = Prozessdateien()
    private var steckbriefe: [Int: Steckbrief] = [:]
    private var apps = Apps()
    private var appsGelesen = Rechner.laufzeit
    private var runde = 0

    static var laufzeit: Double {
        var zeit = timespec()
        clock_gettime(CLOCK_BOOTTIME, &zeit)
        return Double(zeit.tv_sec) + Double(zeit.tv_nsec) / 1e9
    }

    /// Eltern kommen vor ihren Kindern an die Reihe. Damit sind auch die Zeiten der Kinder zuerst gelesen, siehe `Zeitbuch`.
    mutating func nimmAuf() -> Aufnahme? {
        runde += 1
        var neue: [Int: Steckbrief] = [:], prozesse: [Int: Prozess] = [:], ausweise: [Int: Ausweis] = [:], kinderzeiten: [Int: Double] = [:]
        for pid in Prozessdateien.nummern(in: "/proc") {
            guard let zustand = dateien.zustand(pid) else { continue }
            var steckbrief: Steckbrief
            if let schon = steckbriefe[pid], schon.gilt(zustand) { steckbrief = schon } else { steckbrief = lies(pid, zustand, neue[zustand.elternPID]) }

            // Wer seit dem letzten Mal nicht gerechnet hat, will es auch jetzt nicht. Alle Fäden zu fragen ist teuer.
            let warAktiv = zustand.eigene != steckbrief.takte || steckbrief.wollteRechnen
            let willRechnen = pid != Int(getpid()) && (zustand.willRechnen || zustand.faeden > 1 && warAktiv && dateien.willEinFadenRechnen(pid))
            steckbrief.takte = zustand.eigene
            steckbrief.wollteRechnen = willRechnen
            if !zustand.istKern, abs(zustand.seiten - steckbrief.seiten) > 256 || runde % 16 == pid % 16 {
                steckbrief.speicherGB = speicherGB(pid)
                steckbrief.seiten = zustand.seiten
            }

            neue[pid] = steckbrief
            prozesse[pid] = Prozess(pid: pid, elternPID: zustand.elternPID, willRechnen: willRechnen, istBeendet: zustand.istBeendet, rechenzeit: Double(zustand.eigene) / Zustand.takteJeSekunde,
                                    speicherGB: steckbrief.speicherGB, befehl: steckbrief.befehl, app: steckbrief.app?.name, istSystem: steckbrief.istSystem, istUrsprung: steckbrief.istUrsprung)
            kinderzeiten[pid] = Double(zustand.kinder) / Zustand.takteJeSekunde
            if steckbrief.istEigener { ausweise[pid] = Ausweis(pid, zustand) }
        }
        steckbriefe = neue
        return prozesse.isEmpty ? nil : Aufnahme(prozesse: prozesse, ausweise: ausweise, kinderzeiten: kinderzeiten)
    }

    func programm(_ prozess: Prozess) -> Programm? { steckbriefe[prozess.pid]?.programm }
    func arbeitsordner(_ ausweis: Ausweis) -> String? { Prozessdateien.ziel("/proc/\(ausweis.pid)/cwd") }

    private static let sitzungen: Set<String> = ["gnome-shell", "plasmashell", "kwin_wayland", "kwin_x11", "cinnamon", "xfce4-session", "sway", "Hyprland", "niri", "labwc"]

    private mutating func lies(_ pid: Int, _ zustand: Zustand, _ eltern: Steckbrief?) -> Steckbrief {
        let nutzer = dateien.nutzer(pid), gruppen = zustand.istKern ? "" : dateien.text("/proc/\(pid)/cgroup") ?? "", befehl = zustand.istKern ? "" : dateien.befehl(pid)
        let pfad = zustand.istKern ? "" : Self.pfad(pid, zustand, befehl)
        // Eine App, die erst seit Kurzem installiert ist, fehlt sonst bis zum nächsten Start.
        if Self.laufzeit - appsGelesen > 600 { (apps, appsGelesen) = (Apps(), Self.laufzeit) }

        let ebenen = gruppen.split(whereSeparator: { "/\n".contains($0) })
        let container = ebenen.contains { $0.hasPrefix("docker-") } ? "Docker" : ebenen.contains { $0.hasPrefix("libpod-") } ? "Podman" : nil
        let ausGruppe = ebenen.reversed().lazy.compactMap(apps.app).first
        let istEigener = nutzer == getuid() && !zustand.istKern
        // Menschen zählt Linux ab 1000, Container weit dahinter.
        let gehoertSystem = zustand.istKern || container == nil && !istEigener && !(1000..<60_000).contains(nutzer)
        let liegtBeimSystem = ausGruppe == nil && ["/usr/libexec/", "/usr/lib/systemd/"].contains(where: pfad.hasPrefix)

        var programm = Programm(pfad: pfad, istSystem: gehoertSystem || liegtBeimSystem)
        var app: Apps.App?
        if container == nil, !zustand.istKern, programm != .befehlszeile {
            // Abbilder und Flatpaks sehen ihre Dateien an Orten, die es außerhalb nicht gibt.
            let istAbgeschottet = pfad.hasPrefix("/app/") || pfad.hasPrefix("/tmp/.mount_")
            let istErster = ausGruppe != nil && eltern?.app != ausGruppe
            app = apps.app(datei: pfad) ?? (istAbgeschottet || istErster ? ausGruppe : nil)
            if let app { programm = Programm(pfad: pfad, app: (app.name, app.startdatei)) }
        }
        let gruppe = container.map { Apps.App(name: $0, startdatei: "") } ?? ausGruppe ?? app
        return Steckbrief(start: zustand.start, kennung: zustand.kennung, gelesen: Self.laufzeit, befehl: Befehl(befehl), programm: programm, app: gruppe, istEigener: istEigener,
                          istSystem: gehoertSystem || gruppe == nil && programm.istSystemdienst,
                          istUrsprung: pid == 1 || zustand.elternPID == 1 && zustand.kurzname == "systemd" || Self.sitzungen.contains(zustand.kurzname))
    }

    /// Bei fremden Prozessen verschweigt Linux die Datei. Dann hilft, womit sie aufgerufen wurden, und sonst der Kurzname.
    private static func pfad(_ pid: Int, _ zustand: Zustand, _ befehl: String) -> String {
        if let ziel = Prozessdateien.ziel("/proc/\(pid)/exe") {
            // Manche Programme liegen unter ihrer Versionsnummer, wie `claude/versions/2.1.0`.
            let datei = ziel.split(separator: "/").last ?? ""
            return datei.first?.isNumber == true ? zustand.kurzname : ziel
        }
        let aufruf = befehl.prefix { $0 != " " }
        return aufruf.hasPrefix("/") ? String(aufruf) : zustand.kurzname
    }

    /// Was nur diesem Prozess gehört, auch der ausgelagerte Teil. So zählt ihn auch der Mac.
    private func speicherGB(_ pid: Int) -> Double {
        dateien.lies("/proc/\(pid)/status") { Double(Prozessdateien.zahl("RssAnon:", in: $0) + Prozessdateien.zahl("VmSwap:", in: $0)) / 1_048_576 } ?? 0
    }

    /// Ab einem Zehntel der Zeit warten Programme spürbar auf Speicher.
    static func speicherIstKnapp() -> Bool {
        let dateien = Prozessdateien()
        let wartet = dateien.text("/proc/pressure/memory").flatMap { $0.firstMatch(of: /some avg10=([\d.]+)/) }.flatMap { Double($0.1) } ?? 0
        return wartet >= 10 || dateien.lies("/proc/meminfo") { Prozessdateien.zahl("MemAvailable:", in: $0) * 100 < Prozessdateien.zahl("MemTotal:", in: $0) * 6 } == true
    }

    /// Fedora und Ubuntu lagern in einen zusammengepressten Teil des Arbeitsspeichers aus, andere auf die Platte.
    static let lagertAufPlatte = Prozessdateien().text("/proc/swaps")?.split(separator: "\n").dropFirst().contains { !$0.hasPrefix("/dev/zram") } ?? false

    static func ausgelagertGB() -> Double {
        Prozessdateien().lies("/proc/meminfo") { Double(Prozessdateien.zahl("SwapTotal:", in: $0) - Prozessdateien.zahl("SwapFree:", in: $0)) / 1_048_576 } ?? 0
    }

    /// Sekunden seit der letzten Eingabe mit Maus oder Tastatur. Das weiß nur der Arbeitsbereich. Sagt er nichts, gilt der Rechner als benutzt.
    static var ruhe: Double {
        guard let bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nil, nil) else { return 0 }
        defer { g_object_unref(bus.roh) }
        // Der erste Schalter heißt: den Dienst nicht eigens starten.
        guard let antwort = g_dbus_connection_call_sync(bus, "org.gnome.Mutter.IdleMonitor", "/org/gnome/Mutter/IdleMonitor/Core", "org.gnome.Mutter.IdleMonitor", "GetIdletime",
                                                        nil, nil, GDBusCallFlags(rawValue: 1), 200, nil, nil) else { return 0 }
        defer { g_variant_unref(antwort) }
        let wert = g_variant_get_child_value(antwort, 0)
        defer { g_variant_unref(wert) }
        return Double(g_variant_get_uint64(wert)) / 1000
    }
}
