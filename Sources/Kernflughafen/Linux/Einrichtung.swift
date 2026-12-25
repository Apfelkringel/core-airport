import Flughafen
import Foundation
import Gtk

/// Raum, Fensterfront und alles dahinter. Ändert sich nur mit dem Tageslicht.
@MainActor
final class Kulisse {
    let licht: Tageslicht
    private let hinten: Aufnahmebild
    private let vorn: Aufnahmebild
    private let halle: Lichtbild, vorfeld: Lichtbild
    private let istDunkel: Bool

    /// Die Fensterfront im Hallenbild, wie in `Modelle/halle.py`.
    private static let fenster = CGRect(x: Modelle.hallenrahmen.minX, y: -97, width: Modelle.hallenrahmen.width, height: 193)
    private static let pfosten = (-14...14).flatMap { (feld: Int) -> [CGRect] in
        let x = 600 + Double(feld) * 170
        return [(x, 7), (x + 85, 2.4)].filter { $0.0 > Modelle.hallenrahmen.minX + 5 && $0.0 < Modelle.hallenrahmen.maxX - 5 }
            .map { CGRect(x: $0 - $1 / 2, y: fenster.minY, width: $1, height: fenster.height) }
    }

    init(_ licht: Tageslicht, istDunkel: Bool, _ schalter: [Schalterbild], wie alte: Kulisse?) {
        self.licht = licht
        self.istDunkel = istDunkel
        let halle = alte?.halle ?? Lichtbild(istDunkel ? "halle-dunkel" : "halle-hell", mitSaum: true), vorfeld = alte?.vorfeld ?? Lichtbild("vorfeld")
        (self.halle, self.vorfeld) = (halle, vorfeld)
        hinten = Aufnahmebild { leinwand in
            halle.male(leinwand, in: Modelle.hallenrahmen, licht)
            // Gerendert ist einen Punkt mehr, oben und unten.
            leinwand.ausschnitt(Self.fenster) { vorfeld.male(leinwand, in: Self.fenster.insetBy(dx: 0, dy: -1), licht) }
        }
        vorn = Aufnahmebild { leinwand in
            // Die Pfosten stehen vor den Flugzeugen, also kommt ihr Stück vom Hallenbild noch einmal darüber.
            let raum = Aufnahmebild { halle.male($0, in: Modelle.hallenrahmen, licht) }
            for pfosten in Self.pfosten { leinwand.ausschnitt(pfosten) { leinwand.zeige(raum) } }
            schalter.forEach { $0.maleImBoden(leinwand) }
            schalter.forEach { $0.maleTor(leinwand) }
        }
    }

    func male(_ leinwand: Leinwand, _ simulation: Simulation) {
        leinwand.zeige(hinten)
        leinwand.ausschnitt(Self.fenster) {
            let flugzeuge = (0..<Hallenplan.bahnen).compactMap { nummer in simulation.flugzeug(nummer).map { (nummer, $0) } }
            for (nummer, flugzeug) in flugzeuge.sorted(by: { $0.1.ort.y < $1.1.ort.y }) {
                let ort = CGPoint(x: flugzeug.ort.x, y: flugzeug.ort.y - flugzeug.hoehe), zelle = Modelle.lage(flugzeug)
                leinwand.getoent(Farbe(red: 0.05, green: 0.08, blue: 0.2, alpha: 1), 0.34 * licht.nacht) {
                    leinwand.getoent(Farbe(red: 0.93, green: 0.42, blue: 0.24, alpha: 1), 0.24 * licht.abendrot * (1 - licht.nacht)) { leinwand.zelle(Modelle.flugzeuge[nummer], zelle, bei: ort) }
                }
                let leuchten = max(licht.abendrot * 0.7, licht.nacht)
                if leuchten > 0 { for bogen in [Modelle.flugzeugschein, Modelle.flugzeuglicht] { leinwand.deckend(leuchten) { leinwand.zelle(bogen, zelle, bei: ort) } } }
            }
        }
        leinwand.zeige(vorn)
    }
}

/// Theke, Tor dahinter und das Schild mit Nummer und Auslastung.
@MainActor
final class Schalterbild {
    let fuss: CGPoint
    private let tor: CGPoint
    private let mass: Double
    private let bogen: Modelle.Bogen, imBoden: Modelle.Bogen
    private let istLangsam: Bool
    private let nummer: Int
    private var haltung = Modelle.Haltung.wach
    private var bedienung: (bahn: Int, anteil: Double)?
    private var prozent = ""
    private var tafel = Aufnahmebild { _ in }

    /// Wo die Tafel über der Theke hängt, von deren linker oberer Ecke aus.
    private static let tafelort = CGPoint(x: 62, y: 24)

    init(nummer: Int, von anzahl: Int, istLangsam: Bool) {
        self.nummer = nummer
        self.istLangsam = istLangsam
        mass = min(1, Hallenplan.schalterabstand(anzahl) / 107)
        fuss = CGPoint(x: Hallenplan.schalter(nummer, von: anzahl).x, y: Hallenplan.wandkante + 14)
        tor = Hallenplan.tor(nummer, von: anzahl)
        bogen = Modelle.schalter[nummer % Modelle.schalter.count]
        imBoden = Modelle.schalterImBoden[nummer % Modelle.schalter.count]
        maleTafel()
    }

    var schild: CGRect? {
        let ecke = CGPoint(x: Self.tafelort.x - Modelle.schilder.fuss.x + 33 - bogen.fuss.x, y: Self.tafelort.y - Modelle.schilder.fuss.y + 45 - bogen.fuss.y)
        return CGRect(x: fuss.x + ecke.x * mass, y: fuss.y + ecke.y * mass, width: 90 * mass, height: 27 * mass)
    }

    func stelle(_ schalter: Simulation.Schalter, _ bedienung: (bahn: Int, anteil: Double)?, ruhig: Bool) {
        self.bedienung = bedienung
        haltung = schalter.schlaeft ? .schlaeft : ruhig ? .wach : .stempelt(bedienung?.anteil ?? 0)
    }

    func beschrifte(_ schalter: Simulation.Schalter) {
        let neu = schalter.auslastung.formatted(.percent.precision(.fractionLength(0)).locale(.anzeige))
        guard neu != prozent else { return }
        prozent = neu
        maleTafel()
    }

    private func maleTafel() {
        tafel = Aufnahmebild { leinwand in
            leinwand.zelle(Modelle.schilder, Hallenplan.bahnen, bei: Modelle.schilder.fuss)
            leinwand.zeige(Schrift("\(nummer + 1)", 15, .schwer), bei: CGPoint(x: 39, y: 49), Farben.gelb)
            leinwand.zeige(Schrift(istLangsam ? "🐢" : "🐇", 14, .halbfett), bei: CGPoint(x: 60, y: 49), Farben.weiss)
            let zahl = Schrift(prozent, 11.5, .halbfett)
            leinwand.zeige(zahl, bei: CGPoint(x: 117 - zahl.groesse.width, y: 51), Farben.weiss)
        }
    }

    func maleTor(_ leinwand: Leinwand) { leinwand.an(tor, x: mass, y: mass) { leinwand.zelle(Modelle.tor, bei: .zero) } }

    func maleImBoden(_ leinwand: Leinwand) {
        leinwand.deckend(Double(Modelle.spiegelung)) { leinwand.an(fuss, x: mass, y: -mass) { leinwand.zelle(imBoden, Modelle.Haltung.wach.rawValue, bei: .zero) } }
    }

    func male(_ leinwand: Leinwand) {
        leinwand.an(fuss, x: mass, y: mass) {
            leinwand.zelle(bogen, haltung.rawValue, bei: .zero)
            leinwand.an(CGPoint(x: -bogen.fuss.x, y: -bogen.fuss.y)) {
                if let bedienung, bedienung.anteil > 0 {
                    let balken = CGRect(x: 34, y: 99, width: 56 * bedienung.anteil, height: 4)
                    leinwand.ausschnitt(balken, ecken: 1.5) { leinwand.flaeche(balken, Farben.bahnen[bedienung.bahn]) }
                }
                leinwand.an(CGPoint(x: Self.tafelort.x - Modelle.schilder.fuss.x, y: Self.tafelort.y - Modelle.schilder.fuss.y)) { leinwand.zeige(tafel) }
            }
        }
    }
}

/// Eine Bahn: Bänder, das Licht am Boden, das Schild vor dem Eingang und die Zahl derer, die nicht mehr hineinpassen.
@MainActor
final class Bahnbild {
    private let nummer: Int, kerne: Int
    private let fuss: CGPoint, ueberlauf: CGPoint
    private var gezeigt: Angaben?
    private var tafel = Aufnahmebild { _ in }, anhaenger = Aufnahmebild { _ in }
    var licht = 0.0

    private struct Angaben: Equatable {
        var titel: String?
        var wartende = 0, ohnePlatz = 0
        var kerne = "", fuellung = 0.0
        var stehtHinten = false, boardingBeendet = false
    }

    /// Der schwarze Teil und das Farbfeld im Bild, wie in `Modelle/einrichtung.py`.
    private static let glas = CGRect(x: 61, y: 11, width: 81, height: 58), farbfeld = CGRect(x: 9.5, y: 11, width: 43, height: 58)

    init(_ nummer: Int, kerne: Int) {
        (self.nummer, self.kerne) = (nummer, kerne)
        let bahnende = Double(Hallenplan.reihen) * Hallenplan.reihentiefe
        fuss = CGPoint(x: Hallenplan.punkt(nummer, quer: Hallenplan.bahnbreite / 2, tief: bahnende).x, y: Hallenplan.bahnBeginn + bahnende + 92)
        // Am geschlossenen Stück des letzten Bands, neben dem Eingang.
        ueberlauf = Hallenplan.punkt(nummer, quer: (Hallenplan.durchgang(vor: Hallenplan.reihen).upperBound + Hallenplan.bahnbreite) / 2, tief: bahnende)
    }

    var schild: CGRect? { gezeigt?.titel == nil ? nil : CGRect(x: fuss.x - Modelle.schilder.fuss.x + 5, y: fuss.y - Modelle.schilder.fuss.y + 6, width: 142, height: 68) }

    var stehendes: [(tiefe: Double, male: (Leinwand) -> Void)] {
        let nummer = nummer, farbe = Farben.bahnen[nummer]
        let baender: [(Double, (Leinwand) -> Void)] = (0...Hallenplan.reihen).map { reihe in
            let ecke = Hallenplan.punkt(nummer, quer: 0, tief: Double(reihe) * Hallenplan.reihentiefe)
            let bild = Aufnahmebild { $0.zelle(Modelle.baender, nummer * 3 + (reihe == Hallenplan.reihen ? 2 : reihe % 2), bei: ecke) }
            return (ecke.y + 1, { $0.zeige(bild) })
        }
        let lichter: [(Double, (Leinwand) -> Void)] = (0..<Hallenplan.reihen).map { reihe in
            let ecken = [(0, 0), (Hallenplan.bahnbreite, 0), (Hallenplan.bahnbreite, 1), (0, 1)].map { Hallenplan.punkt(nummer, quer: $0.0, tief: (Double(reihe) + $0.1) * Hallenplan.reihentiefe) }
            return (ecken[0].y + 2, { [unowned self] in if licht > 0 { $0.flaeche(ecken, farbe.deckend(licht)) } })
        }
        // Das Schild steht vor allen, die hinter den Bändern zum Eingang gehen.
        return baender + lichter + [(fuss.y - 65, { [unowned self] in $0.zeige(tafel) }), (ueberlauf.y + 1.5, { [unowned self] in $0.zeige(anhaenger) })]
    }

    func zeige(_ bahn: Simulation.Bahn) {
        var neu = Angaben()
        if let gruppe = bahn.gruppe {
            neu = Angaben(titel: gruppe.titel, wartende: bahn.wollenRechnen, ohnePlatz: bahn.ohnePlatz, kerne: bahn.boardingBeendet ? wort(de: "geschlossen", en: "closed") : bahn.verbrauch.alsKerne,
                          fuellung: (min(1, bahn.verbrauch / Double(kerne)) * 200).rounded() / 200, stehtHinten: bahn.stehtHinten, boardingBeendet: bahn.boardingBeendet)
        }
        neu.ohnePlatz = bahn.ohnePlatz
        guard neu != gezeigt else { return }
        gezeigt = neu
        tafel = Aufnahmebild { leinwand in if let titel = neu.titel { leinwand.an(CGPoint(x: fuss.x - Modelle.schilder.fuss.x, y: fuss.y - Modelle.schilder.fuss.y)) { maleTafel(leinwand, titel, neu) } } }
        anhaenger = Aufnahmebild { if neu.ohnePlatz > 0 { maleAnhaenger($0, neu.ohnePlatz) } }
    }

    private func maleTafel(_ leinwand: Leinwand, _ titel: String, _ angaben: Angaben) {
        leinwand.zelle(Modelle.schilder, nummer, bei: Modelle.schilder.fuss)
        if angaben.boardingBeendet {
            leinwand.symbol("airplane-mode", in: CGRect(x: Self.farbfeld.midX - 14, y: Self.farbfeld.midY - 14, width: 28, height: 28), Farben.tinte)
        } else {
            let zahl = Schrift("\(angaben.wartende)", angaben.wartende > 99 ? 19 : 25, .schwer), masse = zahl.groesse
            leinwand.zeige(zahl, bei: CGPoint(x: Self.farbfeld.midX - masse.width / 2, y: 31 - masse.height / 2), Farben.tinte)
            leinwand.symbol("system-users", in: CGRect(x: Self.farbfeld.midX - 8, y: 48, width: 16, height: 16), Farben.tinte)
        }
        maleName(leinwand, titel)
        leinwand.zeige(Schrift(angaben.kerne, 12, .halbfett), bei: CGPoint(x: Self.glas.minX, y: 42.5), Farben.weiss.deckend(0.78))
        if angaben.stehtHinten { leinwand.zeige(Schrift("🐢", 13, .halbfett), bei: CGPoint(x: Self.glas.maxX - 17, y: 41.5), Farben.weiss) }

        // Ein Feld je Kern des Rechners, gefüllt nach Verbrauch.
        let breite = Self.glas.width / Double(kerne), luecke = min(1.6, breite * 0.25), voll = Self.glas.width * angaben.fuellung
        for kern in 0..<kerne {
            let beginn = Double(kern) * breite, feld = CGRect(x: Self.glas.minX + beginn, y: 60, width: breite - luecke, height: 5)
            leinwand.flaeche(feld, Farben.weiss.deckend(0.16))
            if voll > beginn { leinwand.flaeche(CGRect(x: feld.minX, y: 60, width: min(feld.width, voll - beginn), height: 5), Farben.bahnen[nummer]) }
        }
    }

    /// So groß wie möglich in einer Zeile, sonst in zwei kleineren. Getrennt wird nur zwischen Wörtern.
    private func maleName(_ leinwand: Leinwand, _ titel: String) {
        let platz = Self.glas.width, zweizeilig = 12.5
        func breite(_ text: some StringProtocol, _ groesse: Double) -> Double { Schrift(String(text), groesse, .fett).groesse.width }
        let breitestes = titel.split(separator: " ").map { breite($0, zweizeilig) }.max() ?? 0
        let inEinerZeile = [16, 15, 14, 13].first { breite(titel, $0) <= platz } ?? (titel.contains(" ") ? nil : max(9.5, zweizeilig * platz / breitestes))
        let schrift = Schrift(titel, inEinerZeile ?? max(9.5, min(zweizeilig, zweizeilig * platz / breitestes)), .fett)
        schrift.passeEin(platz + 3, zeilen: inEinerZeile == nil ? 2 : 1)
        leinwand.zeige(schrift, bei: CGPoint(x: Self.glas.minX, y: inEinerZeile == nil ? 11.5 : 26 - schrift.groesse.height / 2), Farben.weiss)
    }

    private func maleAnhaenger(_ leinwand: Leinwand, _ anzahl: Int) {
        let zahl = Schrift("+\(anzahl)", 13, .schwer), masse = zahl.groesse, breite = (masse.width + 13).rounded()
        let rahmen = CGRect(x: ueberlauf.x - breite / 2, y: ueberlauf.y - 19 - 9.5, width: breite, height: 19)
        leinwand.ausschnitt(rahmen, ecken: 5) { leinwand.flaeche(rahmen, Farben.bahnen[nummer]) }
        leinwand.zeige(zahl, bei: CGPoint(x: rahmen.midX - masse.width / 2, y: rahmen.midY - masse.height / 2), Farben.tinte)
    }
}
