import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import QuartzCore
import Testing
@testable import Flughafen
@testable import Kernflughafen

private let agenten = Gruppe.app("T3 Code"), laden = Gruppe.vorhaben("laden"), chrome = Gruppe.app("Google Chrome")

private func posten(_ gruppe: Gruppe, _ pfad: String = "/x", wollenRechnen: Int = 0, kerne: Double = 0) -> Posten {
    var posten = Posten(.init(gruppe: gruppe, programm: Programm(pfad: pfad)))
    posten.exemplare = 1
    posten.wollenRechnen = wollenRechnen
    posten.kerne = kerne
    posten.speicherGB = 3
    return posten
}

private func stand(_ posten: [Posten]) -> Stand { Stand(auslastung: Array(repeating: 1, count: 10), posten: posten, ausgelagertGB: 0) }

private func stand(_ anzahl: [Gruppe: Int], verbrauch: [Gruppe: Double]) -> Stand {
    stand(Set(anzahl.keys).union(verbrauch.keys).map { posten($0, wollenRechnen: anzahl[$0, default: 0], kerne: verbrauch[$0, default: 0]) })
}

private struct Zuschauer {
    var simulation = Simulation()
    var bedient: [Gruppe: Int] = [:]
    private var orte: [Figur.ID: CGPoint] = [:]
    private var gaeste: Set<Figur.ID> = []
    private static let bild = 1.0 / 30

    mutating func schauZu(sekunden: Int) {
        for _ in 0..<(sekunden * 30) {
            simulation.weiter(um: Self.bild)
            var neueOrte: [Figur.ID: CGPoint] = [:]
            for person in simulation.personen {
                let ort = person.ort
                neueOrte[person.id] = ort
                guard let vorher = orte[person.id], vorher != ort else { continue }
                #expect(hypot(ort.x - vorher.x, ort.y - vorher.y) <= Person.hoechsttempo * Self.bild + 0.01, "Niemand springt")
                #expect(!Self.baender.contains { kreuzt($0, (vorher, ort)) }, "Niemand geht durch ein Absperrband")
                #expect(Self.baender.allSatisfy { abstand(ort, $0) >= 15 }, "Niemand streift ein Absperrband, eine Figur ist 30 breit")
            }
            orte = neueOrte
            let personen = simulation.personen
            for (i, person) in personen.enumerated() {
                #expect(!personen[(i + 1)...].contains { $0.beruehrt(person) }, "Niemand läuft durch andere oder ihr Gepäck")
                guard let koffer = person.koffer else { continue }
                #expect(!Self.baender.contains { kreuzt($0, (person.ort, koffer)) || abstand(koffer, $0) < 5 }, "Kein Koffer steckt im Absperrband")
            }
            for bahn in simulation.bahnen {
                let stellen = bahn.schlange.map(\.stelle)
                #expect(zip(stellen, stellen.dropFirst()).allSatisfy { $0 - $1 >= Hallenplan.platzbreite - 0.01 }, "Alle halten Abstand")
            }
            let jetzt = simulation.schalter.compactMap(\.gast)
            for gast in jetzt where !gaeste.contains(gast.id) { bedient[simulation.bahnen[gast.figur.bahn].gruppe!, default: 0] += 1 }
            gaeste = Set(jetzt.map(\.id))
        }
    }

    private static let baender: [(CGPoint, CGPoint)] = (0..<Hallenplan.bahnen).flatMap { bahn in
        let breite = Hallenplan.bahnbreite, ende = Double(Hallenplan.reihen) * Hallenplan.reihentiefe
        let seiten = [0, breite].map { (Hallenplan.punkt(bahn, quer: $0, tief: 0), Hallenplan.punkt(bahn, quer: $0, tief: ende)) }
        return seiten + (0...Hallenplan.reihen).flatMap { reihe in
            let durchgang = Hallenplan.durchgang(vor: reihe), tief = Double(reihe) * Hallenplan.reihentiefe
            return [(0, durchgang.lowerBound), (durchgang.upperBound, breite)].filter { $0.0 < $0.1 }.map {
                (Hallenplan.punkt(bahn, quer: $0.0, tief: tief), Hallenplan.punkt(bahn, quer: $0.1, tief: tief))
            }
        }
    }
}

private func abstand(_ p: CGPoint, _ g: (CGPoint, CGPoint)) -> Double {
    let (dx, dy) = (g.1.x - g.0.x, g.1.y - g.0.y)
    let anteil = max(0, min(1, ((p.x - g.0.x) * dx + (p.y - g.0.y) * dy) / (dx * dx + dy * dy)))
    return hypot(p.x - g.0.x - anteil * dx, p.y - g.0.y - anteil * dy)
}

private func kreuzt(_ a: (CGPoint, CGPoint), _ b: (CGPoint, CGPoint)) -> Bool {
    func seite(_ p: CGPoint, _ g: (CGPoint, CGPoint)) -> Double {
        (g.1.x - g.0.x) * (p.y - g.0.y) - (g.1.y - g.0.y) * (p.x - g.0.x)
    }
    return seite(a.0, b) * seite(a.1, b) < 0 && seite(b.0, a) * seite(b.1, a) < 0
}

@Test func bahnenFolgenDerMessung() {
    var halle = Zuschauer()
    halle.simulation.uebernimm(stand([agenten: 20, .macos: 3], verbrauch: [agenten: 8, .macos: 2]), neuBeginnen: true)
    halle.schauZu(sekunden: 20)
    let phasen: [(ziel: [Gruppe: Int], verbrauch: [Gruppe: Double])] = [
        ([agenten: 60, chrome: 5], [agenten: 9, chrome: 1]),
        ([agenten: 4, .macos: 40], [agenten: 0.5, .macos: 9.5]),
        ([agenten: 1, chrome: 0], [agenten: 8, chrome: 0.3]),
    ]
    for (ziel, verbrauch) in phasen {
        for _ in 0..<20 {
            halle.simulation.uebernimm(stand(ziel, verbrauch: verbrauch), neuBeginnen: false)
            halle.schauZu(sekunden: 3)
        }
        for bahn in halle.simulation.bahnen {
            let (gezaehlt, kerne) = bahn.gruppe.map { (ziel[$0, default: 0], verbrauch[$0, default: 0]) } ?? (0, 0)
            #expect(abs(bahn.wollenRechnen - max(gezaehlt, Int(kerne.rounded(.up)))) <= 1, "\(String(describing: bahn.gruppe))")
            #expect(bahn.anzahl == bahn.wollenRechnen, "Auf dem Schild steht, wie viele da sind: \(String(describing: bahn.gruppe))")
        }
    }
}

@Test func schalterBedienenNachRechenzeit() {
    var halle = Zuschauer()
    let verbrauch: [Gruppe: Double] = [agenten: 5, laden: 2.5, chrome: 0.5, .macos: 2]
    halle.simulation.uebernimm(stand([agenten: 50, laden: 30, .macos: 20], verbrauch: verbrauch), neuBeginnen: true)
    halle.schauZu(sekunden: 400)
    let gesamt = Double(halle.bedient.values.reduce(0, +))
    #expect(gesamt > 600)
    for (gruppe, kerne) in verbrauch {
        #expect(abs(Double(halle.bedient[gruppe, default: 0]) / gesamt - kerne / 10) < 0.03, "\(gruppe)")
    }
}

@Test func hintenHeisstNurLangsameSchalter() {
    var simulation = Simulation()
    var hintere = posten(laden, wollenRechnen: 20, kerne: 4)
    hintere.anordnungen = [hintere.id]
    let andere = [posten(agenten, wollenRechnen: 20, kerne: 4), posten(.macos, wollenRechnen: 9, kerne: 2)]
    simulation.uebernimm(Stand(auslastung: Array(repeating: 1, count: 10), sparkerne: 6, posten: andere + [hintere], ausgelagertGB: 0), neuBeginnen: true)
    var gaeste: [Bool: Int] = [:]
    for _ in 0..<(120 * 30) {
        simulation.weiter(um: 1.0 / 30)
        for schalter in simulation.schalter {
            guard let gast = schalter.gast, simulation.bahnen[gast.figur.bahn].gruppe == laden else { continue }
            gaeste[schalter.istLangsam, default: 0] += 1
        }
    }
    #expect(gaeste[true, default: 0] > 1000)
    #expect(gaeste[false] == nil)
    #expect(simulation.bahnen.filter(\.stehtHinten).map(\.gruppe) == [laden], "Nur diese Tafel zeigt die Schildkröte")
}

@Test(arguments: [("2026-12-22T11:00:00Z", 0.0, 0.0), ("2026-12-22T15:10:00Z", 1, 0), ("2026-12-22T18:00:00Z", 1, 1), ("2026-06-21T17:00:00Z", 0, 0), ("2026-06-21T22:00:00Z", 1, 1)])
func draussenIstEsSoHellWieInWirklichkeit(zeit: String, abendrot: Double, nacht: Double) throws {
    let licht = Tageslicht(um: try Date(zeit, strategy: .iso8601), in: try #require(TimeZone(identifier: "Europe/Berlin")))
    #expect(abs(licht.abendrot - abendrot) < 0.2 && abs(licht.nacht - nacht) < 0.2, "\(licht)")
}

@Test func prozesseLandenBeiIhremVorhaben() throws {
    let zeilen = [
        "50 1 S 0:01.00 2048 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome --user-data-dir=/var/folders/x/test",
        "51 50 R 1:02.50 2048 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer --key=geheim",
        "60 1 R 0:00.10 2048 /usr/libexec/trustd --agent",
        "70 1 S 0:00.10 2048 /Applications/T3 Code (Nightly).app/Contents/MacOS/T3 Code (Nightly)",
        "71 70 R 0:00.10 2048 claude",
        "72 71 R 0:00.10 2048 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome --headless",
        "80 1 R 0:00.10 2048 /opt/runner/bin/python3",
        "90 1 R 0:00.10 2048 /opt/homebrew/bin/redis-server",
        "73 71 R 0:00.10 2048 /opt/homebrew/bin/node pruefe.mjs",
        "74 72 R 0:00.10 2048 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer",
        "91 1 R 0:00.10 2048 /opt/homebrew/bin/python3",
        "92 1 R 0:00.10 2048 /opt/homebrew/bin/python3",
        "93 1 R 0:00.10 2048 /Volumes/X/Lager/apps/Google Chrome.app/Contents/MacOS/Google Chrome",
        "94 93 R 0:00.10 2048 /Volumes/X/Lager/apps/Google Chrome.app/Contents/MacOS/Google Chrome Helper --type=renderer",
    ]
    let prozesse = Dictionary(uniqueKeysWithValues: zeilen.compactMap { Prozess(zeile: $0[...]) }.map { ($0.pid, $0) })
    var orte = [71: "/Volumes/X/T3-Code-Home/worktrees/laden/kasse", 80: "/Volumes/X/actions-runner-1/_work/Laden-app/Laden-app",
                73: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/absender", 91: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/laden/web", 92: "/Volumes/X/SDKS/rattle/arbeit-mj6omwqx/absender"]
        .compactMapValues { Arbeitsort($0, home: "/Users/ich") }
    var vorhaben = Vorhabenliste()
    vorhaben.vereinheitliche(&orte)
    var zuordnung = Zuordnung(prozesse, orte: orte)
    let erwartet: [Int: Gruppe] = [51: .geister, 60: .macos, 70: .app("T3 Code (Nightly)"), 71: laden, 72: laden, 80: laden, 90: .rest,
                                    73: laden, 74: laden, 91: laden, 92: .vorhaben("rattle"), 93: .app("Google Chrome")]
    for (pid, gruppe) in erwartet { #expect(zuordnung.ergebnis(try #require(prozesse[pid])).gruppe == gruppe, "\(pid)") }
    #expect(prozesse[51]?.rechenzeit == 62.5)
    for (pid, soll) in [72: true, 74: true, 93: false, 94: false] { #expect(zuordnung.istFerngesteuert(try #require(prozesse[pid])) == soll, "\(pid)") }
}

@Test(arguments: [
    ("/opt/homebrew/Frameworks/Python.app/Contents/MacOS/Python -m pytest -q tests/kasse.py", "Tests", nil),
    ("/opt/bin/python3 -W ignore -u scripts/preise_laden.py --key geheim", "Python", "preise_laden"),
    ("/Users/ich/Library/Application Support/laden/bin/python3 -I /Users/ich/Library/Application Support/laden/waage.py", "Python", "waage"),
    ("python3 -m http.server 8000", "Webserver", nil), ("python3 -m laden.cli geheim", "Python", "laden"),
    ("python3 -c import_geheim geheim.py", "Python", nil), ("python3 main.py", "Python", nil), ("python3 geheim", "Python", nil),
    ("python3 /tmp/lauf_4a0e466c281a.py", "Python", nil), ("python3", "Python", nil), ("mein titel mit geheim", "Python", nil),
    ("node node_modules/vite/bin/vite.js build", "Webseiten-Bau", nil), ("node /x/node_modules/.bin/vitest", "Tests", nil),
    ("node --require geheim.js --test kasse.js", "Tests", nil), ("node pruefe.e2e.mjs", "Tests", nil), ("npm run dev", "npm", nil),
    ("node /x/node_modules/@firma/werkzeug-mcp/dist/index.js --token geheim", "KI-Werkzeug", nil), ("node /opt/homebrew/bin/codex", "Codex", nil),
    ("node ./bin/RunnerService.js", "GitHub-Runner", nil), ("bun run server.ts", "Bun", "server"), ("node -e geheim.js", "Node.js", nil),
] as [(String, String, String?)])
func skripteHeissenNachDemWasSieTun(befehl: String, name: String, skript: String?) throws {
    let interpreter = name == "Bun" ? "bun" : befehl.contains("node") || befehl.hasPrefix("npm") ? "node" : "python3"
    let zeilen = ["50 1 R 0:00.10 2048 \(befehl)", "51 50 R 0:00.10 2048 \(interpreter) -c hilfsprozess", "52 1 R 0:00.10 2048 \(interpreter) -e hilfsprozess"]
    let prozesse = Dictionary(uniqueKeysWithValues: zeilen.compactMap { Prozess(zeile: $0[...]) }.map { ($0.pid, $0) })
    let zuordnung = Zuordnung(prozesse, orte: [:], programme: prozesse.mapValues { _ in Programm(pfad: "/x/\(interpreter)") })
    let programm = try #require(zuordnung.programm(prozesse[50]!))
    #expect(programm.name == name && programm.skript == skript)
    if interpreter == "python3" { #expect(zuordnung.programm(prozesse[51]!) == programm, "Hilfsprozesse gehören zu ihrem Skript") }
    #expect(zuordnung.programm(prozesse[52]!) == Programm(pfad: "/x/\(interpreter)"))
}

@Test func bahnenEntstehenUndVerschwinden() {
    var halle = Zuschauer()
    func miss(_ verbrauch: [Gruppe: Double], runden: Int) -> [Gruppe?] {
        for runde in 0..<runden {
            halle.simulation.uebernimm(stand(verbrauch.mapValues { Int($0 * 3) }, verbrauch: verbrauch), neuBeginnen: runde == 0 && halle.simulation.schalter.isEmpty)
            halle.schauZu(sekunden: 2)
        }
        return halle.simulation.bahnen.map(\.gruppe)
    }
    let vier = Dictionary(uniqueKeysWithValues: (1...4).map { (Gruppe.vorhaben("v\($0)"), 2.0) })
    let anfangs = miss(vier, runden: 3)
    #expect(anfangs[0] == nil && anfangs[1...4].allSatisfy { vier[$0!] != nil })

    let voll = miss(vier.merging([.app("Neu"): 1.5, .app("Fast"): 1.7]) { $1 }, runden: 20)
    #expect(Array(voll[1...4]) == Array(anfangs[1...4]))
    #expect(voll[0] == .app("Neu") || voll[0] == .app("Fast"))

    let danach = miss([.geister: 1, .vorhaben("riese"): 6], runden: 60)
    #expect(danach[0] == .geister)
    #expect(danach.contains(.vorhaben("riese")))
    #expect(danach.count { $0 == nil } == 3, "Beendete Vorhaben räumen ihre Bahn")
}

@Test func beiVollerLastStehtKeineBahnLeer() {
    var halle = Zuschauer()
    var leer = 0
    for runde in 0..<60 {
        let welle = runde / 20
        let vorhaben = (0..<8).map { posten(.vorhaben("v\($0 + welle * 5)"), wollenRechnen: 6 + $0, kerne: 0.02) }
        halle.simulation.uebernimm(stand(vorhaben + [posten(.macos, wollenRechnen: 40, kerne: 9)]), neuBeginnen: runde == 0)
        halle.schauZu(sekunden: 2)
        leer += halle.simulation.bahnen.indices.count { i in i < 5 && !halle.simulation.personen.contains { $0.figur.bahn == i } }
    }
    #expect(leer < 60 * 5 / 10, "Wer ansteht, bekommt eine Bahn, auch wenn er kaum zum Rechnen kommt: \(leer)")
}

@Test func ohneZuschauerStehtAllesSofortRichtig() {
    let bleibt = Gruppe.vorhaben("bleibt"), geht = Gruppe.vorhaben("geht"), kommt = Gruppe.vorhaben("kommt")
    var simulation = Simulation()
    simulation.uebernimm(stand([bleibt: 6, geht: 9, .macos: 2], verbrauch: [bleibt: 3, geht: 4, .macos: 1]), neuBeginnen: true)
    let platz = simulation.bahn(bleibt)
    for _ in 0..<8 {
        simulation.uebernimm(stand([bleibt: 6, kommt: 12, .macos: 2], verbrauch: [bleibt: 3, kommt: 5, .macos: 1]), neuBeginnen: false, nach: 10, ohneZuschauer: true)
        for bahn in simulation.bahnen { #expect(bahn.anzahl == bahn.wollenRechnen && !bahn.boardingBeendet) }
    }
    #expect(simulation.bahn(bleibt) == platz, "Wer bleibt, wechselt die Bahn nicht")
    #expect(simulation.bahnen[simulation.bahn(kommt)].wollenRechnen == 12)
    #expect(!simulation.bahnen.contains { $0.gruppe == geht })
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

    var simulation = Simulation()
    for (anzahl, neu) in [([chrome: 9, python: 3], true), ([chrome: 2, python: 10], false)] {
        let gemessen = anzahl.map { programm, zahl in
            var posten = Posten(.init(gruppe: .rest, programm: programm))
            posten.wollenRechnen = zahl
            posten.kerne = 1.5
            posten.exemplare = 4
            posten.speicherGB = programm == chrome ? 3 : 1
            return posten
        }
        for runde in 0..<40 {
            simulation.uebernimm(stand(gemessen), neuBeginnen: neu && runde == 0)
            for _ in 0..<90 { simulation.weiter(um: 1.0 / 30) }
        }
        for (programm, soll) in anzahl {
            #expect(abs(simulation.personen.count { $0.figur.programm == programm } - soll) <= 2, "\(programm.name)")
        }
        #expect(simulation.personen.allSatisfy { ($0.figur.koffer > 0) == ($0.figur.programm == chrome) }, "Koffer ab einem halben Gigabyte je Prozess")
    }
}

@Test func beendeteKinderZaehlenNurEinmal() {
    var buch = Zeitbuch()
    func miss(_ zeiten: [Int: Rechenzeit]) -> Double? { buch.verbrauch(bis: zeiten)[10] }
    func eltern(_ kinder: Double) -> Rechenzeit { Rechenzeit(elternPID: 1, eigene: 5, kinder: kinder) }
    func kind(von pid: Int, _ eigene: Double, beendet: Bool = false) -> Rechenzeit { Rechenzeit(elternPID: pid, eigene: eigene, kinder: beendet ? nil : 0, istBeendet: beendet) }

    _ = miss([10: eltern(0), 11: kind(von: 10, 3600), 12: kind(von: 11, 7200), 13: kind(von: 10, 500), 14: kind(von: 10, 900)])
    #expect(miss([10: eltern(10_802), 13: kind(von: 10, 0, beendet: true), 14: kind(von: 10, 900)]) == 2, "Kind und Enkel enden zugleich")
    #expect(miss([10: eltern(11_302), 14: kind(von: 10, 900)]) == 0, "Ein beendetes Kind wird später abgeholt")
    #expect(miss([10: eltern(11_302)]) == 0)
    #expect(miss([10: eltern(12_203)]) == 1, "Die Gutschrift kommt erst eine Messung später")
    #expect(miss([10: eltern(12_207)]) == 4, "Kurze Befehle zählen beim Elternprozess")
}

@Test func ranglisteStehtImmerNachDerGezeigtenZahl() {
    var liste = Rangliste(), umstellungen = 0
    var zufall = SystemRandomNumberGenerator()
    let programme = (0..<12).map { "/p\($0)" }
    for messung in 0..<300 {
        let vorher = liste.liste(nach: .kerne).map { "\($0.id.programm.name) \($0.kerne)" }
        let jetzt = programme.filter { _ in Bool.random(using: &zufall) }.map { posten(.rest, $0, wollenRechnen: Int.random(in: 0...2, using: &zufall), kerne: Double.random(in: 0...3, using: &zufall)) }
        liste.uebernimm(stand(jetzt), neuBeginnen: messung == 0, haeltStill: false)
        let zeilen = liste.liste(nach: .kerne)
        #expect(zip(zeilen, zeilen.dropFirst()).allSatisfy { Mass.kerne.gerundet($0) >= Mass.kerne.gerundet($1) }, "Kein Balken ist länger als der darüber")
        #expect(zip(zeilen, zeilen.dropFirst()).allSatisfy { ($0.kerne * 10).rounded() >= ($1.kerne * 10).rounded() })
        if vorher != zeilen.map({ "\($0.id.programm.name) \($0.kerne)" }) { umstellungen += 1 }
    }
    #expect(umstellungen <= 101, "Neu geordnet wird nur alle sechs Sekunden")
}

@Test func ranglisteBleibtRuhig() {
    var liste = Rangliste()
    func miss(_ a: Double, _ b: Double, neu: Bool = false, still: Bool = false) -> [String] {
        for _ in 0..<15 { liste.uebernimm(stand([posten(.rest, "/a", kerne: a), posten(.rest, "/b", kerne: b)]), neuBeginnen: neu, haeltStill: still) }
        return liste.liste(nach: .kerne).map(\.id.programm.name)
    }
    #expect(miss(2, 1, neu: true) == ["a", "b"])
    #expect(miss(2, 2.04) == ["a", "b"], "Wer gleich viel anzeigt, wechselt nicht")
    #expect(miss(1, 4, still: true) == ["a", "b"], "Unter dem bewegten Zeiger wechselt niemand")
    #expect(miss(1, 4) == ["b", "a"])

    func pausiere(_ messungen: Int) -> [String] {
        for _ in 0..<messungen { liste.uebernimm(stand([posten(.rest, "/b", kerne: 4)]), neuBeginnen: false, haeltStill: false) }
        return liste.liste(nach: .kerne).map(\.id.programm.name)
    }
    #expect(pausiere(12) == ["b", "a"], "Wer kurz Pause macht, behält seine Zeile")
    #expect(pausiere(40) == ["b"])

    var wartender = posten(.rest, "/c", kerne: 0)
    wartender.wollenRechnen = 2
    liste.uebernimm(stand([wartender, posten(.rest, "/a", kerne: 1)]), neuBeginnen: true, haeltStill: false)
    #expect(liste.liste(nach: .kerne).map(\.id.programm.name) == ["a", "c"], "Wer ansteht, fehlt nicht in der Liste")
}

@Test func heuteZaehltAuchWasNichtMehrLaeuft() throws {
    let abends = try Date("2026-12-22T23:30:00+01:00", strategy: .iso8601), fertig = posten(laden, "/a", kerne: 3), laeuft = posten(laden, "/b", kerne: 0.5)
    var bilanz = Tagesbilanz(um: abends)
    bilanz.zaehle([fertig, laeuft], ueber: 600, um: abends)
    bilanz.zaehle([laeuft], ueber: 600, um: abends)
    var liste = Rangliste(), jetzt = stand([laeuft])
    jetzt.heute = bilanz.kernsekunden
    liste.uebernimm(jetzt, neuBeginnen: true, haeltStill: false)
    #expect(liste.liste(nach: .heute).map(\.heute) == [1800, 600])
    #expect(liste.liste(nach: .kerne).map(\.id) == [laeuft.id])
    bilanz.zaehle([laeuft], ueber: 60, um: abends.addingTimeInterval(86_400))
    #expect(bilanz.kernsekunden == [laeuft.id: 30], "Ein neuer Tag beginnt bei null")
}

@Test func knapperSpeicherNenntDenGroessten() {
    var wache = Speicherwache(), gross = posten(laden, "/a"), klein = posten(chrome, "/b"), system = posten(.macos, "/usr/libexec/x")
    let beginn = Date.now
    (gross.speicherGB, klein.speicherGB, system.speicherGB) = (6, 2, 20)
    func fresser(knapp: Bool, nach sekunden: Double) -> Gruppe? {
        var jetzt = stand([gross, klein, system])
        jetzt.speicherIstKnapp = knapp
        wache.merke(jetzt, um: beginn.addingTimeInterval(sekunden))
        return wache.fresser?.gruppe
    }
    #expect(fresser(knapp: false, nach: 0) == nil)
    #expect(fresser(knapp: true, nach: 2) == laden, "macOS selbst kann niemand beenden")
    #expect(fresser(knapp: false, nach: 12) == laden, "Die Anzeige flackert nicht")
    #expect(fresser(knapp: false, nach: 40) == nil)
}

@Test func fertigIstErstWerWegbleibt() {
    var wache = Fertigwache(), bau = posten(laden, "/a")
    let beginn = Date.now
    bau.seit = beginn.addingTimeInterval(-600)
    wache.erwarte(bau)
    func fertige(_ laeuft: Bool, _ sekunden: Range<Int>) -> [Fertigwache.Fertig] {
        sekunden.flatMap { wache.merke(laeuft ? [bau.id] : [], um: beginn.addingTimeInterval(Double($0))) }
    }
    #expect(fertige(true, 0..<20).isEmpty)
    #expect(fertige(false, 20..<28).isEmpty && fertige(true, 28..<40).isEmpty, "Zwischen zwei Schritten ist kurz nichts zu sehen")
    #expect(fertige(false, 40..<90).map(\.dauer) == [640])
}

@Test func einStauWirdEinmalGemeldet() {
    var wache = Stauwache()
    let beginn = Date.now
    func melden(_ wartende: Int, _ sekunden: Range<Int>) -> Int { sekunden.count { wache.merke(wartende, kerne: 10, um: beginn.addingTimeInterval(Double($0))) } }
    #expect(melden(25, 0..<50) == 0, "Kurzes Gedränge ist kein Stau")
    #expect(melden(15, 50..<60) == 0)
    #expect(melden(25, 60..<300) == 1)
    #expect(melden(8, 300..<330) + melden(25, 330..<500) == 0, "Eine kurze Lücke macht keinen neuen Stau")
    #expect(melden(8, 500..<600) + melden(25, 600..<700) == 1)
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

private func antwort(_ marke: String, pruefsumme: String?, text: String = "", paket: URL = URL(string: "https://example.org/a.zip")!) throws -> Data {
    let anhaenge = ["Core-Airport.zip", "Kernflughafen.zip"].map { ["name": $0, "digest": pruefsumme.map { "sha256:" + $0 }, "browser_download_url": paket.absoluteString] }
    return try JSONSerialization.data(withJSONObject: ["tag_name": marke, "body": text, "html_url": "https://example.org", "assets": anhaenge.map { $0.mapValues { $0 ?? NSNull() as Any } }] as [String: Any])
}

@Test func updateErkenntNeuereFassung() throws {
    let null = String(repeating: "0", count: 64)
    let versionen = ["3.0", "3.0.1", "3.1", "3.9", "v3.10", "10.0"].compactMap(Version.init)
    #expect(versionen.count == 6 && versionen == versionen.sorted())
    #expect(Version("3.1") == Version("v3.1.0"))
    #expect(["", "3", "3.x", "3.1-beta", "3.1.2.3"].allSatisfy { Version($0) == nil })

    let daten = try antwort("v3.1", pruefsumme: null, text: "- New\r\n- Fast\r\n\r\n## Deutsch\r\n\r\n- Neu\r\n- Schnell\r\n")
    #expect(try Veroeffentlichung(github: daten, sprache: .deutsch).neuigkeiten == ["Neu", "Schnell"])
    #expect(try Veroeffentlichung(github: daten, sprache: .englisch).neuigkeiten == ["New", "Fast"])
    #expect(throws: Veroeffentlichung.Unlesbar.self, "Ohne Prüfsumme wird nichts angeboten") { try Veroeffentlichung(github: antwort("v3.1", pruefsumme: nil)) }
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

@Test func platzMachenLaesstAppsVorn() throws {
    func laufend(_ pfad: String, kerne: Double = 1, hinten: Bool = false, in gruppe: Gruppe? = nil, _ programm: Programm? = nil) -> Posten {
        var eintrag = Posten(Posten.ID(gruppe: gruppe ?? (pfad.hasPrefix("/usr") ? .macos : laden), programm: programm ?? Programm(pfad: pfad)))
        eintrag.exemplare = 1
        eintrag.kerne = kerne
        eintrag.eigene = [Ausweis(pid: 1, start: 1)]
        if hinten { eintrag.anordnungen = [eintrag.id] }
        return eintrag
    }
    let chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    let app = laufend(chrome), testbrowser = laufend(chrome, try #require(Programm(pfad: chrome).ferngesteuert))
    let skript = laufend("/opt/homebrew/bin/python3"), system = laufend("/usr/libexec/dienst"), ruhend = laufend("/opt/a/rustc", kerne: 0), eigenes = laufend("/opt/a/ffmpeg", hinten: true)
    let dienst = laufend("/opt/homebrew/bin/cloudflared", kerne: 0.2, in: .rest), umwandlung = laufend("/opt/homebrew/bin/ffmpeg", kerne: 2, in: .rest), chat = laufend("/Applications/ChatGPT.app/Contents/MacOS/ChatGPT")
    let messung = Stand(auslastung: [1, 1, 0.5, 0.5], sparkerne: 2, posten: [app, testbrowser, skript, system, ruhend, eigenes, dienst, umwandlung, chat], ausgelagertGB: 0)

    var platz = Platzmacher()
    #expect(platz.merke(messung).isEmpty, "Von selbst schiebt er niemanden")
    platz.beginne()
    #expect(Set(platz.merke(messung).map(\.id)) == [testbrowser.id, skript.id, umwandlung.id], "Apps, macOS und kleine Dienste bleiben vorn")
    platz.nimmAus([skript.id])
    #expect(Set(platz.merke(messung).map(\.id)) == [testbrowser.id, umwandlung.id], "Wen man selbst vorlässt, der bleibt vorn")
    #expect(platz.machenPlatz.count == 2)
    platz.beginne()
    #expect(platz.beende() == [testbrowser.id, umwandlung.id], "Was vorher schon hinten stand, bleibt dort")
    #expect(!platz.istAn)
}

@Test func verlaufUeberstehtNeustart() throws {
    func gruppen(_ simulation: Simulation) -> [Gruppe?] { simulation.bahnen.map(\.gruppe) }
    let zuerst = stand([laden: 3, .macos: 2], verbrauch: [laden: 2, .macos: 1])
    let danach = stand([laden: 3, agenten: 9, .macos: 2], verbrauch: [laden: 2, agenten: 6, .macos: 1])
    let beginn = Date(timeIntervalSince1970: 0)
    var vorher = Simulation(), verlauf = Verlauf()
    vorher.uebernimm(zuerst, neuBeginnen: true)
    verlauf.merke(vorher.bahnen.map { ($0.gruppe, $0.wollenRechnen) }, um: beginn)

    var geladen = try JSONDecoder().decode(Verlauf.self, from: JSONEncoder().encode(verlauf))
    var nachher = Simulation(wie: try #require(geladen.punkte.last).bahnen.map(\.gruppe))
    nachher.uebernimm(danach, neuBeginnen: true)
    geladen.merke(nachher.bahnen.map { ($0.gruppe, $0.wollenRechnen) }, um: beginn.addingTimeInterval(8))

    #expect(geladen.abschnitte.map(\.count) == [2], "Die Kurve läuft ohne Lücke weiter")
    #expect(gruppen(nachher).firstIndex(of: laden) == gruppen(vorher).firstIndex(of: laden), "Gleiche Bahn, gleiche Farbe, auch wenn jetzt jemand mehr rechnet")
    #expect(gruppen(nachher).contains(agenten))
}

@Test func appsGehenNurVorSolangeJemandDaIst() {
    var istAn = false
    func danach(stau: Bool = true, ruhe: Double = 0) -> Bool {
        istAn = Platzautomatik.machtPlatz(schon: istAn, istStau: stau, ruhe: ruhe)
        return istAn
    }
    #expect(!danach(stau: false))
    #expect(!danach(ruhe: 100), "Niemand da, niemand hat etwas davon")
    #expect(danach())
    #expect(danach(ruhe: 200), "Wer liest, ist noch da")
    #expect(!danach(ruhe: 301), "Allein darf der Hintergrund wieder voll rechnen")
    #expect(danach(), "Zurück am Mac")
    #expect(!danach(stau: false), "Stau vorbei")

    var wache = Stauwache()
    wache.nimmStauAn(10, kerne: 10)
    #expect(!wache.istStau)
    wache.nimmStauAn(11, kerne: 10)
    #expect(wache.istStau, "Wer den Schalter umlegt, wartet nicht erst eine Minute")
}

@Test func tagesverlaufNenntDenSchuldigen() throws {
    let beginn = Date(timeIntervalSinceReferenceDate: 600_000)
    var tag = Tagesverlauf()
    tag.merke(stand([laden: 30, .macos: 2], verbrauch: [:]).posten, um: beginn, nach: 2)
    tag.merke(stand([laden: 6, .macos: 2], verbrauch: [:]).posten, um: beginn.addingTimeInterval(10), nach: 10)
    tag.merke(stand([agenten: 4], verbrauch: [:]).posten, um: beginn.addingTimeInterval(5000), nach: 4990)
    tag = try JSONDecoder().decode(Tagesverlauf.self, from: JSONEncoder().encode(tag))

    #expect(tag.abschnitte.map(\.beginn) == [beginn, beginn.addingTimeInterval(4800)], "Ohne Messung bleibt eine Lücke")
    #expect(tag.abschnitte.map(\.wartende) == [12, 4], "Seltenere Messungen zählen länger")
    #expect(tag.abschnitte[0].spitze?.gruppe == laden)

    tag.merke([posten(laden, "/a", wollenRechnen: 3), posten(agenten, "/b", wollenRechnen: 9)] + (0..<30).map { posten(.macos, "/klein\($0)", wollenRechnen: 1) }, um: beginn.addingTimeInterval(9000), nach: 2)
    tag.merke([], um: beginn.addingTimeInterval(9600), nach: 2)
    let voll = tag.abschnitte[2]
    #expect(voll.anstehende.prefix(2).map(\.wartende) == [9, 3], "Die Größten zuerst")
    #expect(voll.anstehende.count == Tagesverlauf.behalten && voll.wartende == 42, "Kleine fallen aus der Liste, nicht aus der Summe")
    #expect(!tag.abschnitte[3].kenntProgramme)

    tag.merke([], um: beginn.addingTimeInterval(87_100), nach: 2)
    #expect(tag.abschnitte.count == 4, "Älter als ein Tag fällt weg")
}

@Test func tagesverlaufLiestDieVorigeFassung() throws {
    var tag = Tagesverlauf()
    tag.merke(stand([laden: 5], verbrauch: [:]).posten, um: Date(timeIntervalSinceReferenceDate: 600_000), nach: 2)
    var alt = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(tag)) as? [String: [[String: Any]]])
    alt["abschnitte"]?[0]["programme"] = nil
    tag = try JSONDecoder().decode(Tagesverlauf.self, from: JSONSerialization.data(withJSONObject: alt))
    #expect(tag.abschnitte[0].wartende == 5 && !tag.abschnitte[0].kenntProgramme)
}
