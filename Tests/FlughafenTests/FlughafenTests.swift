import Foundation
import Testing
@testable import Flughafen
@testable import Kernflughafen

let agenten = Gruppe.app("T3 Code"), laden = Gruppe.vorhaben("laden"), chrome = Gruppe.app("Google Chrome")

func posten(_ gruppe: Gruppe, _ pfad: String = "/x", wollenRechnen: Int = 0, kerne: Double = 0) -> Posten {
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
    let laufende = [prozess(50, von: 1, befehl), prozess(51, von: 50, "\(interpreter) -c hilfsprozess"), prozess(52, von: 1, "\(interpreter) -e hilfsprozess")]
    let prozesse = Dictionary(uniqueKeysWithValues: laufende.map { ($0.pid, $0) })
    let zuordnung = Zuordnung(prozesse, orte: [:], programme: prozesse.mapValues { _ in Programm(pfad: "/x/\(interpreter)") })
    let programm = try #require(zuordnung.programm(prozesse[50]!))
    #expect(programm.name == name && programm.skript == skript)
    if interpreter == "python3" { #expect(zuordnung.programm(prozesse[51]!) == programm, "Hilfsprozesse gehören zu ihrem Skript") }
    #expect(zuordnung.programm(prozesse[52]!) == Programm(pfad: "/x/\(interpreter)"))
}

@Test(arguments: [
    ("ruby -r json worker.rb", "worker"), ("ruby -rjson worker.rb", "worker"), ("ruby -e geheim.rb", nil),
    ("deno run -r server.ts", "server"), ("deno run --reload server.ts", "server"), ("deno run -e geheim.ts", nil),
    ("php -r geheim.php", nil), ("php seite.php", "seite"),
] as [(String, String?)])
func jederInterpreterHatEigeneSchalter(befehl: String, skript: String?) {
    #expect(Aufruf(befehl)?.name == skript)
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

func antwort(_ marke: String, pruefsumme: String?, text: String = "", paket: URL = URL(string: "https://example.org/a.zip")!) throws -> Data {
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

@Test func platzMachenLaesstAppsVorn() throws {
    func laufend(_ programm: Programm, kerne: Double = 1, hinten: Bool = false, in gruppe: Gruppe = laden) -> Posten {
        var eintrag = Posten(Posten.ID(gruppe: gruppe, programm: programm))
        eintrag.exemplare = 1
        eintrag.kerne = kerne
        eintrag.eigene = [Ausweis(pid: 1, start: 1)]
        if hinten { eintrag.anordnungen = [eintrag.id] }
        return eintrag
    }
    let app = laufend(chromeApp), testbrowser = laufend(try #require(chromeApp.ferngesteuert))
    let skript = laufend(Programm(pfad: "/opt/bin/python3")), system = laufend(Programm(pfad: "/usr/libexec/dienst"), in: .macos)
    let ruhend = laufend(Programm(pfad: "/opt/a/rustc"), kerne: 0), eigenes = laufend(Programm(pfad: "/opt/a/ffmpeg"), hinten: true)
    let dienst = laufend(Programm(pfad: "/opt/bin/cloudflared"), kerne: 0.2, in: .rest), umwandlung = laufend(Programm(pfad: "/opt/bin/ffmpeg"), kerne: 2, in: .rest), chat = laufend(chatApp)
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

@Test func inDerHalleStehenDieGemessenen() {
    let chrome = chromeApp, python = Programm(pfad: "/opt/bin/python3")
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
