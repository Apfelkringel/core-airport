import CryptoKit
import Darwin
import Foundation
import QuartzCore
import Testing
@testable import Flughafen
@testable import Kernflughafen

let chromeApp = Programm(pfad: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
let chatApp = Programm(pfad: "/Applications/ChatGPT.app/Contents/MacOS/ChatGPT")

func prozess(_ pid: Int, von elternPID: Int, _ befehl: String) -> Prozess {
    Prozess(pid: pid, elternPID: elternPID, willRechnen: true, istBeendet: false, rechenzeit: 0.1, speicherGB: 0.002, befehl: Befehl(befehl))
}

@Test func prozesseLandenBeiIhremVorhaben() throws {
    let laufende = [
        prozess(50, von: 1, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome --user-data-dir=/var/folders/x/test"),
        prozess(51, von: 50, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer --key=geheim"),
        prozess(60, von: 1, "/usr/libexec/trustd --agent"),
        prozess(70, von: 1, "/Applications/T3 Code (Nightly).app/Contents/MacOS/T3 Code (Nightly)"),
        prozess(71, von: 70, "claude"),
        prozess(72, von: 71, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome --headless"),
        prozess(80, von: 1, "/opt/runner/bin/python3"),
        prozess(90, von: 1, "/opt/homebrew/bin/redis-server"),
        prozess(73, von: 71, "/opt/homebrew/bin/node pruefe.mjs"),
        prozess(74, von: 72, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer"),
        prozess(91, von: 1, "/opt/homebrew/bin/python3"),
        prozess(92, von: 1, "/opt/homebrew/bin/python3"),
        prozess(93, von: 1, "/Volumes/X/Lager/apps/Google Chrome.app/Contents/MacOS/Google Chrome"),
        prozess(94, von: 93, "/Volumes/X/Lager/apps/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer"),
    ]
    let prozesse = Dictionary(uniqueKeysWithValues: laufende.map { ($0.pid, $0) })
    var orte = [71: "/Volumes/X/T3-Code-Home/worktrees/laden/kasse", 80: "/Volumes/X/actions-runner-1/_work/Laden-app/Laden-app",
                73: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/absender", 91: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/laden/web", 92: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/absender"]
        .compactMapValues { Arbeitsort($0, home: "/Users/ich") }
    var vorhaben = Vorhabenliste()
    vorhaben.vereinheitliche(&orte)
    var zuordnung = Zuordnung(prozesse, orte: orte)
    let erwartet: [Int: Gruppe] = [51: .geister, 60: .macos, 70: .app("T3 Code (Nightly)"), 71: laden, 72: laden, 80: laden, 90: .rest,
                                    73: laden, 74: laden, 91: laden, 92: .vorhaben("rattle"), 93: .app("Google Chrome")]
    for (pid, gruppe) in erwartet { #expect(zuordnung.ergebnis(try #require(prozesse[pid])).gruppe == gruppe, "\(pid)") }
    for (pid, soll) in [72: true, 74: true, 93: false, 94: false] { #expect(zuordnung.istFerngesteuert(try #require(prozesse[pid])) == soll, "\(pid)") }
}

@Test func figurenTragenDasRichtigeLogo() {
    let chrome = Programm(pfad: "/Applications/Google Chrome.app/Contents/Frameworks/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper")
    #expect(chrome.name == "Google Chrome")
    #expect(chrome.logos.first == .app(pfad: "/Applications/Google Chrome.app"))
    let python = Programm(pfad: "/opt/homebrew/Frameworks/Python.framework/Versions/3.15/Resources/Python.app/Contents/MacOS/Python")
    #expect(python.name == "Python")
    #expect(Programm(pfad: "/usr/libexec/trustd").logos == [.symbol("apple.logo")])
    #expect(Programm(pfad: "/opt/bin/pad_reconnect").istNamenlos)
    #expect(Programm(pfad: "/usr/libexec/fseventsd").name == "Dateiüberwachung")
    #expect(chrome.ferngesteuert?.name == "Testbrowser" && python.ferngesteuert == nil)
    #expect(Programm(pfad: "/opt/homebrew/Cellar/go/1.26/libexec/pkg/tool/darwin_arm64/compile") == Programm(pfad: "/opt/homebrew/bin/go"))
    #expect(Programm(pfad: "/private/var/folders/x/T/go-build12/b001/auth.test").name == "Go-Tests")
    #expect(Programm(pfad: "/Users/ich/laden/target/debug/deps/laden_tests-4a0e466c281a88fc").name == "Rust-Tests")
    #expect(Programm(pfad: "/bin/cat") == Programm(pfad: "/opt/homebrew/bin/bash"), "Gleicher Name heißt eine Zeile")
    #expect(Programm(pfad: "/Users/ich/laden/bau/laden_tests").name == "Tests")
}

@Test(arguments: [
    ("/Volumes/X/T3-Code-Home/worktrees/laden/neue-kasse/web", "laden", "neue-kasse"),
    ("/Volumes/X/Active/Wetter/_umfeld/worktrees/karte-laden", "Wetter", "karte-laden"),
    ("/Volumes/X/T3-Code-Home/scratch/2026-12-18-lerne-rattle-961c060d", "lerne-rattle", nil),
    ("/Volumes/X/T3-Code-Home/worktrees/scratch/t3-d94bcd98-31f53124d201e3a6/2026-12-19-baue-website-825bcc99/web", "baue-website", nil),
    ("/Volumes/X/actions-runner-7/_work.noindex/wetter/wetter", "wetter", nil),
    ("/Volumes/X/T3-Code-Home/worktrees/laden/t3-d7524460", "laden", nil),
    ("/Users/ich/Developer/notizen/app", "notizen", nil), ("/Users/ich/notizen", "notizen", nil), ("/Volumes/X/SDKS/rattle/quelle", "rattle", nil),
    ("/private/tmp/winterfilm/klang", "winterfilm", nil), ("/private/tmp/claude-501/x", nil, nil), ("/private/tmp", nil, nil),
    ("/Volumes/X/Active/Websites/laden-web/bilder", "laden-web", nil), ("/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/absender", "rattle", nil),
    ("/Volumes/X/actions-runner-7", nil, nil), ("/Users/ich", nil, nil), ("/", nil, nil), ("/Users/ich/Library/Caches/x", nil, nil),
] as [(String, String?, String?)])
func ordnerSagtWoranGearbeitetWird(pfad: String, vorhaben: String?, auftrag: String?) {
    let ort = Arbeitsort(pfad, home: "/Users/ich")
    #expect(ort?.vorhaben == vorhaben)
    #expect(ort?.auftrag == auftrag)
}

@Test func filmMaltHintenStehendeZuerst() throws {
    func flaeche(_ farbe: CGColor?, tiefe: Double, _ kinder: [CALayer] = []) -> CALayer {
        let ebene = CALayer()
        ebene.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        ebene.backgroundColor = farbe
        ebene.zPosition = tiefe
        kinder.forEach(ebene.addSublayer)
        return ebene
    }
    let band = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), figur = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    let halle = flaeche(nil, tiefe: 0, [flaeche(nil, tiefe: 0, [flaeche(band, tiefe: 2), flaeche(figur, tiefe: 1)])])
    func rotanteil() throws -> UInt8 {
        var punkte = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try punkte.withUnsafeMutableBytes {
            let c = try #require(CGContext(data: $0.baseAddress, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                           space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            halle.render(in: c)
        }
        return punkte[0]
    }
    #expect(try rotanteil() == 0, "Von selbst malt Core Animation die Figur vor das Band")
    halle.ordneNachTiefe()
    #expect(try rotanteil() == 255)
}

@Test func messungStimmtMitPsUeberein() async throws {
    let shell = Process(), eingabe = Pipe()
    shell.executableURL = URL(filePath: "/bin/sh")
    shell.arguments = ["-c", "read x; i=0; while [ $i -lt 20000 ]; do i=$((i+1)); done; read x; exec /bin/sleep 3600", "zwei\nZeilen", "ä ö"]
    shell.currentDirectoryURL = URL(filePath: "/usr/share")
    shell.standardInput = eingabe
    try shell.run()
    defer { kill(shell.processIdentifier, SIGKILL) }
    let pid = Int(shell.processIdentifier)
    func ps(_ spalte: String, _ pid: Int = pid) throws -> String {
        let ps = Process(), antwort = Pipe()
        ps.executableURL = URL(filePath: "/bin/ps")
        ps.arguments = ["-o", "\(spalte)=", "-p", "\(pid)"]
        ps.environment = ["LC_ALL": "C"]
        ps.standardOutput = antwort
        try ps.run()
        let zeile = antwort.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        return String(decoding: zeile, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var rechner = Rechner()
    func gemessen(_ pid: Int = pid) throws -> Prozess { try #require(rechner.nimmAuf()?.prozesse[pid]) }

    let vorher = try gemessen()
    #expect(vorher.befehl.text.contains("zwei\\012Zeilen ä ö"))
    #expect(!vorher.willRechnen, "Wer auf eine Eingabe wartet, steht nicht an")
    #expect(try rechner.arbeitsordner(#require(Ausweis(pid: pid))) == "/usr/share")

    try eingabe.fileHandleForWriting.write(contentsOf: Data("x\n".utf8))
    while try ps("stat").hasPrefix("R") || gemessen().rechenzeit == vorher.rechenzeit { try await Task.sleep(for: .milliseconds(50)) }
    let zeit = try ps("time").split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    #expect(abs(try gemessen().rechenzeit - zeit) < 0.02)

    try eingabe.fileHandleForWriting.write(contentsOf: Data("x\n".utf8))
    while try ps("comm") != "/bin/sleep" { try await Task.sleep(for: .milliseconds(50)) }
    #expect(try gemessen().befehl.text == "/bin/sleep 3600", "Ein Prozess kann sich in ein anderes Programm verwandeln")
    #expect(try rechner.programm(gemessen()) == Programm(pfad: "/bin/sleep"))
    #expect(try gemessen(1).befehl.text == ps("command", 1), "Fremde Prozesse zählen mit")

    kill(shell.processIdentifier, SIGKILL)
    shell.waitUntilExit()
    #expect(rechner.nimmAuf()?.prozesse[pid] == nil)
}

@Test func werVorgelassenWirdVererbtKeineBremse() async throws {
    let shell = Process(), eingabe = Pipe(), ausgabe = Pipe()
    shell.executableURL = URL(filePath: "/bin/sh")
    // Je Eingabezeile ein Kind, das seinen Elternprozess verliert. Alle schlafen länger, als der Test auf einem überlasteten Mac dauert.
    shell.arguments = ["-c", "echo bereit; while read x; do (sleep 3600 >/dev/null 2>&1 & echo $!); done"]
    shell.standardInput = eingabe
    shell.standardOutput = ausgabe
    try shell.run()
    _ = ausgabe.fileHandleForReading.availableData
    func neuesKind() throws -> Ausweis {
        try eingabe.fileHandleForWriting.write(contentsOf: Data("x\n".utf8))
        let zeile = String(decoding: ausgabe.fileHandleForReading.availableData, as: UTF8.self)
        return try #require(Int(zeile.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { Ausweis(pid: $0) })
    }
    let fremder = Process()
    fremder.executableURL = URL(filePath: "/bin/sleep")
    fremder.arguments = ["3600"]
    try fremder.run()
    let fremdGebremster = try #require(Ausweis(pid: Int(fremder.processIdentifier)))
    fremdGebremster.stelle(hinten: true)
    var kinder: [Ausweis] = []
    let dienst = "local.kernflughafen.bremsprobe"
    func launchctl(_ worte: String...) throws -> String {
        let befehl = Process(), antwort = Pipe()
        befehl.executableURL = URL(filePath: "/bin/launchctl")
        befehl.arguments = worte
        befehl.standardOutput = antwort
        befehl.standardError = FileHandle.nullDevice
        try befehl.run()
        befehl.waitUntilExit()
        return String(decoding: antwort.fileHandleForReading.availableData, as: UTF8.self)
    }
    defer {
        _ = try? launchctl("remove", dienst)
        fremder.terminate()
        kinder.filter(\.gilt).forEach { kill($0.pid, SIGKILL) }
        shell.terminate()
    }
    var auftrag = posten(.vorhaben("bremsprobe"), "/bin/sh")
    auftrag.eigene = [try #require(Ausweis(pid: Int(shell.processIdentifier)))]
    let messung = Messung()
    _ = await messung.messen()

    await messung.schickeNachHinten([auftrag])
    auftrag.eigene.forEach { $0.stelle(hinten: false) }
    _ = await messung.messen()
    #expect(Ausweis.gebremste().isSuperset(of: auftrag.eigene), "Eine verlorene Bremse stellt die nächste Messung nach")
    _ = try launchctl("submit", "-l", dienst, "--", "/bin/sleep", "3600")
    let spaeter = try #require(Int(launchctl("list").split(separator: "\n").first { $0.hasSuffix(dienst) }?.split(separator: "\t").first ?? "").flatMap { Ausweis(pid: $0) })
    // launchd startet erst einen Vermittler, der sich in das Programm verwandelt. Eine Bremse davor ginge verloren.
    while try launchctl("print", "gui/\(getuid())/\(dienst)").contains("state = running") == false { try await Task.sleep(for: .milliseconds(50)) }
    while !Ausweis.gebremste().contains(spaeter) {
        try #require(spaeter.gilt)
        spaeter.stelle(hinten: true)
        try await Task.sleep(for: .milliseconds(200))
    }
    kinder.append(try neuesKind())
    #expect(Ausweis.gebremste().isSuperset(of: kinder), "Kinder erben die Bremse")
    _ = await messung.messen()
    kinder.append(try neuesKind())
    await messung.lassAlleVor()
    kinder.append(try neuesKind())
    #expect(auftrag.eigene.isDisjoint(with: Ausweis.gebremste()))
    #expect(kinder.map(Ausweis.gebremste().contains) == [false, false, false])
    #expect(Ausweis.gebremste().isSuperset(of: [fremdGebremster, spaeter]), "Was jemand anders gebremst hat, bleibt gebremst")

    await messung.schickeNachHinten([auftrag])
    kinder.append(try neuesKind())
    #expect(Ausweis.gebremste().contains(kinder[3]))
    await Messung().raeumeAuf()
    #expect(Ausweis.gebremste().isDisjoint(with: auftrag.eigene.union(kinder)), "Nach einem Absturz löst der nächste Start alle Bremsen")
    #expect(Ausweis.gebremste().isSuperset(of: [fremdGebremster, spaeter]))
}

@Test func updateErsetztNurDurchGepruefteApp() async throws {
    let ordner = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: ordner) }
    func rufe(_ befehl: String, _ worte: String...) throws {
        let prozess = try Process.run(URL(filePath: befehl), arguments: worte)
        prozess.waitUntilExit()
        try #require(prozess.terminationStatus == 0)
    }
    func app(_ name: String, _ version: String, kennung: String = "local.updateprobe", verfaelscht: Bool = false) throws -> URL {
        let app = ordner.appending(path: "\(name)/Probe.app"), inhalt = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: inhalt.appending(path: "MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: inhalt.appending(path: "MacOS/Probe").path)
        let angaben = ["CFBundleIdentifier": kennung, "CFBundleExecutable": "Probe", "CFBundleShortVersionString": version, "CFBundlePackageType": "APPL"]
        try (angaben as NSDictionary).write(to: inhalt.appending(path: "Info.plist"))
        try rufe("/usr/bin/codesign", "--force", "-s", "-", app.path)
        if verfaelscht { try ((angaben.merging(["x": "y"]) { $1 }) as NSDictionary).write(to: inhalt.appending(path: "Info.plist")) }
        return app
    }
    func paket(_ app: URL) throws -> (URL, String) {
        let zip = app.deletingPathExtension().appendingPathExtension("zip")
        try rufe("/usr/bin/ditto", "-c", "-k", "--keepParent", app.path, zip.path)
        return (zip, SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined())
    }
    let alte = try app("alt", "3.0")
    func version() -> String? { NSDictionary(contentsOf: alte.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String }
    func versuche(_ zip: URL, _ summe: String) async throws {
        try await Einbau.ersetze(alte, durch: Veroeffentlichung(github: antwort("v3.1", pruefsumme: summe, paket: zip))) { _ in }
    }
    let (gut, summe) = try paket(app("neu", "3.1"))
    await #expect(throws: Einbau.Fehler.self, "Falsche Prüfsumme") { try await versuche(gut, String(repeating: "0", count: 64)) }
    for schlechte in try [app("fremd", "3.1", kennung: "local.andere"), app("andereVersion", "2.0"), app("verfaelscht", "3.1", verfaelscht: true)] {
        let (zip, summe) = try paket(schlechte)
        await #expect(throws: Einbau.Fehler.self, "\(schlechte.path)") { try await versuche(zip, summe) }
    }
    #expect(version() == "3.0", "Was nicht stimmt, verändert nichts")
    try await versuche(gut, summe)
    #expect(version() == "3.1")
    #expect(try FileManager.default.contentsOfDirectory(atPath: alte.deletingLastPathComponent().path) == ["Probe.app"], "Es bleibt nichts liegen")
}
