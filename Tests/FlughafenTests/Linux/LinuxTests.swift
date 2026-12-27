import Foundation
import Glibc
import Testing
@testable import Flughafen
@testable import Kernflughafen

let chromeApp = Programm(pfad: "/opt/google/chrome/chrome", app: ("Google Chrome", "/usr/share/applications/google-chrome.desktop"))
let chatApp = Programm(pfad: "/opt/ChatGPT/chatgpt", app: ("ChatGPT", "/usr/share/applications/chatgpt.desktop"))

func prozess(_ pid: Int, von elternPID: Int, _ befehl: String) -> Prozess {
    Prozess(pid: pid, elternPID: elternPID, willRechnen: true, istBeendet: false, rechenzeit: 0.1, speicherGB: 0.002, befehl: Befehl(befehl), app: nil, istSystem: false, istUrsprung: false)
}

@Test func prozesseLandenBeiIhremVorhaben() throws {
    func prozess(_ pid: Int, von eltern: Int, _ befehl: String, app: String? = nil, system: Bool = false, ursprung: Bool = false) -> Prozess {
        Prozess(pid: pid, elternPID: eltern, willRechnen: true, istBeendet: false, rechenzeit: 0, speicherGB: 0, befehl: Befehl(befehl), app: app, istSystem: system, istUrsprung: ursprung)
    }
    let programme = [50: chromeApp, 51: chromeApp, 60: Programm(pfad: "/usr/lib/systemd/systemd-journald", istSystem: true), 72: chromeApp]
    let prozesse = Dictionary(uniqueKeysWithValues: [
        prozess(1, von: 0, "/usr/lib/systemd/systemd", system: true, ursprung: true),
        prozess(2, von: 1, "/usr/lib/systemd/systemd --user", system: true, ursprung: true),
        prozess(50, von: 2, "/opt/google/chrome/chrome --user-data-dir=/tmp/test --headless", app: "Google Chrome"),
        prozess(60, von: 1, "/usr/lib/systemd/systemd-journald", system: true),
        prozess(70, von: 2, "/tmp/.mount_T3abc/t3code", app: "T3 Code"),
        prozess(71, von: 70, "claude", app: "T3 Code"),
        prozess(72, von: 71, "/opt/google/chrome/chrome --headless", app: "T3 Code"),
        prozess(80, von: 2, "/opt/runner/bin/python3"),
        prozess(90, von: 2, "/usr/bin/redis-server"),
    ].map { ($0.pid, $0) })
    let orte = [71: "/home/ich/worktrees/laden/kasse", 80: "/home/ich/actions-runner-1/_work/laden/laden"].compactMapValues { Arbeitsort($0, home: "/home/ich") }
    var zuordnung = Zuordnung(prozesse, orte: orte, programme: prozesse.mapValues { programme[$0.pid] ?? Programm(pfad: String($0.befehl.text.prefix { $0 != " " })) })
    let erwartet: [Int: Gruppe] = [50: .geister, 60: .macos, 70: agenten, 71: laden, 72: laden, 80: laden, 90: .rest]
    for (pid, gruppe) in erwartet { #expect(zuordnung.ergebnis(try #require(prozesse[pid])).gruppe == gruppe, "\(pid)") }
}

@Test func figurenTragenDasRichtigeLogo() {
    #expect(chromeApp.logos.first == .app(pfad: "/usr/share/applications/google-chrome.desktop") && chromeApp.istApp)
    #expect(chromeApp.ferngesteuert?.name == "Testbrowser")
    #expect(Programm(pfad: "/usr/bin/python3.15").name == "Python")
    #expect(Programm(pfad: "/usr/lib/systemd/systemd-journald", istSystem: true).istSystemdienst)
    #expect(Programm(pfad: "", istSystem: true).name == "Linux-Kern")
    #expect(Programm(pfad: "/usr/bin/cat") == Programm(pfad: "/bin/bash"), "Gleicher Name heißt eine Zeile")
    #expect(Programm(pfad: "/usr/lib/golang/pkg/tool/linux_amd64/compile").name == "Go")
    #expect(Programm(pfad: "/home/ich/laden/target/debug/deps/laden_tests-4a0e466c281a88fc").name == "Rust-Tests")
    #expect(Programm(pfad: "/opt/bin/pad_reconnect").istNamenlos)
}

@Test(arguments: [
    ("/home/ich/worktrees/laden/neue-kasse/web", "laden", "neue-kasse"), ("/home/ich/workspaces/notizen/app", "notizen", nil), ("/home/ich/notizen", "notizen", nil),
    ("/run/media/ich/Platte/Projekte/wetter", "wetter", nil), ("/mnt/daten/src/wetter/web", "wetter", nil), ("/tmp/winterfilm/klang", "winterfilm", nil),
    ("/tmp/claude-1000/x", nil, nil), ("/tmp", nil, nil), ("/home/ich", nil, nil), ("/", nil, nil), ("/usr/share", nil, nil),
    ("/home/ich/.cache/x", nil, nil), ("/home/ich/.local/share/x", nil, nil), ("/home/ich/.var/app/x", nil, nil),
] as [(String, String?, String?)])
func ordnerSagtWoranGearbeitetWird(pfad: String, vorhaben: String?, auftrag: String?) {
    let ort = Arbeitsort(pfad, home: "/home/ich")
    #expect(ort?.vorhaben == vorhaben)
    #expect(ort?.auftrag == auftrag)
}

@Test func appsStehenInIhrenStartdateien() throws {
    let ordner = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: ordner) }
    func datei(_ pfad: String, _ inhalt: String, _ rechte: Int = 0o644) throws -> String {
        let ziel = ordner.appending(path: pfad)
        try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        try inhalt.write(to: ziel, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: rechte], ofItemAtPath: ziel.path)
        return ziel.resolvingSymlinksInPath().path
    }
    func startdatei(_ kennung: String, _ name: String, _ aufruf: String) throws -> String { try datei("starter/\(kennung).desktop", "[Desktop Entry]\nType=Application\nName=\(name)\nExec=\(aufruf)\n") }
    let programm = try datei("malen/malen", "#!/bin/sh\n", 0o755), helfer = try datei("malen/hilfe/vorschau", "", 0o755)
    let dateien = try [startdatei("org.beispiel.Malen", "Malen (Beta)", "\(programm) %U"), startdatei("malen-neu", "Neues Bild", "\(programm) --neues-bild"), startdatei("skript", "Skript", "sh \(programm)")]
    var apps = Apps(startdateien: dateien)
    let malen = Apps.App(name: "Malen", startdatei: dateien[0])
    let gefundene = [programm, helfer, "/bin/sh", "/usr/bin/sh"].map { apps.app(datei: $0) }
    #expect(gefundene == [malen, malen, nil, nil], "Die Startdatei ohne weitere Argumente ist die App, in ihrem Ordner gehört alles ihr, und eine Shell ist keine App")
    for gruppe in ["app-gnome-org.beispiel.Malen-4711.scope", "app-org.beispiel.Malen-4711.scope", "dbus-:1.2-org.beispiel.Malen@3.service", "app-org.beispiel.Malen@autostart.service"] {
        #expect(apps.app(gruppe: gruppe[...]) == malen, "\(gruppe)")
    }
    for gruppe in ["session-3.scope", "pipewire.service", "app.slice", "tmux-spawn-4711.scope"] { #expect(apps.app(gruppe: gruppe[...]) == nil, "\(gruppe)") }
}

@Test func zeileAusProcWirdRichtigGelesen() throws {
    func zustand(_ zeile: String) -> Zustand? { Array(zeile.utf8).withUnsafeBytes { Zustand($0) } }
    let rest = "7 7 0 -1 4194560 100 0 0 0 250 50 30 20 20 0 3 0 123456 1000000 2048 18446744073709551615 1 1 0"
    let gelesen = try #require(zustand("42 (Web (x) R 1) S 7 \(rest)"))
    #expect(gelesen.kurzname == "Web (x) R 1" && gelesen.elternPID == 7 && gelesen.eigene == 300 && gelesen.kinder == 50)
    #expect(gelesen.faeden == 3 && gelesen.start == 123_456 && gelesen.seiten == 2048 && !gelesen.willRechnen && !gelesen.istKern && !gelesen.istBeendet)
    #expect(zustand("42 (x) R 7 \(rest)")?.willRechnen == true && zustand("42 (x) Z 7 \(rest)")?.istBeendet == true)
    for halbe in ["", "42 (x) S", "42 (x) S ", "42 (x) S 7 7 7"] { #expect(zustand(halbe) == nil, "Ein halb gelesener Prozess zählt nicht: \(halbe)") }
}

@Test func programmnamenTaeuschenKeineAngabenVor() {
    func nutzer(_ text: String) -> Int { Array(text.utf8).withUnsafeBytes { Prozessdateien.zahl("Uid:", in: $0) } }
    #expect(nutzer("Name:\tUid:99999999999\nUmask:\t0022\nUid:\t1000\t1000\t1000\t1000\n") == 1000)
    #expect(nutzer("Uid:\t7\n") == 7 && nutzer("Name:\tUid:5") == 0)
    #expect(nutzer("Uid:\t\(Int.max)\n") == Int.max)
}

@Test func kernlistenWerdenGedeutet() {
    #expect(Kerne.deute("0-3,8,10-11\n") == [0, 1, 2, 3, 8, 10, 11])
    #expect(["", "x", "3-1"].allSatisfy { Kerne.deute($0) == nil })
    #expect(Set(Kerne.reihe) == Set(Kerne.alle) && Kerne.reihe.count == Kerne.alle.count)
    #expect(!Kerne.hinten.isEmpty && Kerne.hinten.count < max(2, Kerne.alle.count))
}

@Test func messungFindetSichSelbst() async throws {
    var rechner = Rechner()
    let ich = Int(getpid()), beginn = Date.now
    let erste = rechner.nimmAuf()
    let vorher = try #require(erste?.prozesse[ich]?.rechenzeit)
    var wert = 0.0
    while beginn.timeIntervalSinceNow > -0.5 { wert += sin(wert + 1) }
    let zweite = rechner.nimmAuf(), aufnahme = try #require(zweite)
    let selbst = try #require(aufnahme.prozesse[ich])
    #expect(selbst.rechenzeit - vorher >= 0.2 && selbst.speicherGB > 0.001 && selbst.elternPID == Int(getppid()))
    let ausweis = try #require(aufnahme.ausweise[ich])
    #expect(ausweis.gilt && abs(ausweis.beginn.timeIntervalSinceNow) < 86_400)
    #expect(rechner.arbeitsordner(ausweis) == FileManager.default.currentDirectoryPath)
}

@Test func werVorgelassenWirdVererbtKeineBremse() async throws {
    func ausweis(_ pid: Int) throws -> Ausweis { Ausweis(pid, try #require(Prozessdateien().zustand(pid))) }
    let shell = Process(), eingabe = Pipe(), ausgabe = Pipe()
    shell.executableURL = URL(filePath: "/bin/sh")
    // Je Eingabezeile ein Kind, das seinen Elternprozess verliert. Alle schlafen länger, als der Test auf einem überlasteten Rechner dauert.
    shell.arguments = ["-c", "echo bereit; while read x; do (sleep 3600 >/dev/null 2>&1 & echo $!); done"]
    shell.standardInput = eingabe
    shell.standardOutput = ausgabe
    try shell.run()
    _ = ausgabe.fileHandleForReading.availableData
    func neuesKind() throws -> Ausweis {
        try eingabe.fileHandleForWriting.write(contentsOf: Data("x\n".utf8))
        return try ausweis(try #require(Int(String(decoding: ausgabe.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))))
    }
    let fremder = Process()
    fremder.executableURL = URL(filePath: "/bin/sleep")
    fremder.arguments = ["3600"]
    try fremder.run()
    let fremdGebremster = try ausweis(Int(fremder.processIdentifier))
    fremdGebremster.stelle(hinten: true)
    var kinder: [Ausweis] = []
    defer {
        // Ein Kind erbt, welche Signale der Testfaden aufhält. Auf SIGTERM hört es womöglich nicht.
        ([fremdGebremster] + kinder).filter(\.gilt).forEach { kill($0.pid, SIGKILL) }
        kill(shell.processIdentifier, SIGKILL)
    }
    var auftrag = posten(.vorhaben("bremsprobe"), "/bin/sh")
    auftrag.eigene = [try ausweis(Int(shell.processIdentifier))]
    let messung = Messung()
    _ = await messung.messen()

    await messung.schickeNachHinten([auftrag])
    #expect(Ausweis.gebremste().isSuperset(of: auftrag.eigene))
    auftrag.eigene.forEach { $0.stelle(hinten: false) }
    _ = await messung.messen()
    #expect(Ausweis.gebremste().isSuperset(of: auftrag.eigene), "Eine verlorene Bremse stellt die nächste Messung nach")
    kinder.append(try neuesKind())
    #expect(Ausweis.gebremste().isSuperset(of: kinder), "Kinder erben die Bremse")
    _ = await messung.messen()
    kinder.append(try neuesKind())
    await messung.lassAlleVor()
    kinder.append(try neuesKind())
    #expect(auftrag.eigene.isDisjoint(with: Ausweis.gebremste()))
    #expect(kinder.map(Ausweis.gebremste().contains) == [false, false, false])
    #expect(Ausweis.gebremste().contains(fremdGebremster), "Was jemand anders gebremst hat, bleibt gebremst")

    await messung.schickeNachHinten([auftrag])
    kinder.append(try neuesKind())
    #expect(Ausweis.gebremste().contains(kinder[3]))
    await Messung().raeumeAuf()
    #expect(Ausweis.gebremste().isDisjoint(with: auftrag.eigene.union(kinder)), "Nach einem Absturz löst der nächste Start alle Bremsen")
    #expect(Ausweis.gebremste().contains(fremdGebremster))
}
