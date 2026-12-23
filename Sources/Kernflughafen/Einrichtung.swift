import AppKit
import Flughafen

@MainActor
final class Beschriftung: CATextLayer {
    private let dicke: NSFont.Weight

    init(_ rahmen: CGRect, groesse: CGFloat, dicke: NSFont.Weight, farbe: NSColor, ausrichtung: CATextLayerAlignmentMode = .left) {
        self.dicke = dicke
        super.init()
        frame = rahmen
        stelle(groesse)
        foregroundColor = farbe.cgColor
        alignmentMode = ausrichtung
    }

    override init(layer: Any) {
        dicke = (layer as! Beschriftung).dicke
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError("nicht vorgesehen") }

    /// Auch derselbe Text würde sonst neu gezeichnet.
    @discardableResult
    func zeige(_ text: String) -> Bool {
        guard string as? String != text else { return false }
        string = text
        return true
    }

    func stelle(_ groesse: CGFloat) {
        font = Self.schrift(groesse, dicke)
        fontSize = groesse
    }

    func breite(_ text: String, _ groesse: CGFloat) -> CGFloat { text.size(withAttributes: [.font: Self.schrift(groesse, dicke)]).width }

    private static func schrift(_ groesse: CGFloat, _ dicke: NSFont.Weight) -> NSFont { .monospacedDigitSystemFont(ofSize: groesse, weight: dicke) }
}

@MainActor
final class SchalterEbene {
    private let theke = CALayer()
    private let spiegelung = CALayer()
    private let tor = CALayer()
    private let tafel = CALayer()
    private let prozent: Beschriftung
    private let balken = CALayer()
    private let bogen: Modelle.Bogen
    private var haltung: Modelle.Haltung?

    var ebenen: [CALayer] { [tor, spiegelung, theke] }
    var schild: (ebene: CALayer, teil: CGRect) { (tafel, CGRect(x: 33, y: 45, width: 90, height: 27)) }

    init(nummer: Int, von anzahl: Int, istLangsam: Bool) {
        let schrumpfen = min(1, Hallenplan.schalterabstand(anzahl) / 107)
        let mass = CGAffineTransform(scaleX: schrumpfen, y: schrumpfen)

        Modelle.tor.zeige(0, auf: tor, bei: Hallenplan.tor(nummer, von: anzahl))
        tor.setAffineTransform(mass)

        let fuss = CGPoint(x: Hallenplan.schalter(nummer, von: anzahl).x, y: Hallenplan.wandkante + 14)
        bogen = Modelle.schalter[nummer % Modelle.schalter.count]
        bogen.zeige(Modelle.Haltung.wach.rawValue, auf: theke, bei: fuss)
        theke.setAffineTransform(mass)
        theke.zPosition = fuss.y
        Modelle.schalterImBoden[nummer % Modelle.schalter.count].zeige(Modelle.Haltung.wach.rawValue, auf: spiegelung, bei: fuss)
        spiegelung.setAffineTransform(mass.scaledBy(x: 1, y: -1))
        spiegelung.opacity = Modelle.spiegelung
        spiegelung.zPosition = -0.5

        balken.anchorPoint = .zero
        balken.frame = CGRect(x: 34, y: 99, width: 0, height: 4)
        balken.cornerRadius = 1.5

        Modelle.schilder.zeige(Hallenplan.bahnen, auf: tafel, bei: CGPoint(x: 62, y: 24))
        let zahl = Beschriftung(CGRect(x: 39, y: 49, width: 24, height: 20), groesse: 15, dicke: .heavy, farbe: Farben.gelb)
        zahl.zeige("\(nummer + 1)")
        prozent = Beschriftung(CGRect(x: 79, y: 51, width: 38, height: 18), groesse: 11.5, dicke: .semibold, farbe: .white, ausrichtung: .right)
        let tempo = CALayer()
        tempo.frame = CGRect(origin: CGPoint(x: 60, y: 48), size: Bilder.tempoGroesse)
        tempo.contents = istLangsam ? Bilder.langsam : Bilder.schnell
        tempo.minificationFilter = .trilinear
        [zahl, prozent, tempo].forEach(tafel.addSublayer)
        [balken, tafel].forEach(theke.addSublayer)
    }

    func zeige(_ schalter: Simulation.Schalter, _ bedienung: (bahn: Int, anteil: Double)?, ruhig: Bool) {
        balken.bounds.size.width = 56 * (bedienung?.anteil ?? 0)
        if let bedienung { balken.backgroundColor = Farben.bahnen[bedienung.bahn].cgColor }
        let neu: Modelle.Haltung = schalter.schlaeft ? .schlaeft : ruhig ? .wach : .stempelt(bedienung?.anteil ?? 0)
        guard neu != haltung else { return }
        haltung = neu
        theke.contentsRect = bogen.ausschnitt(neu.rawValue)
    }

    func beschrifte(_ schalter: Simulation.Schalter) {
        prozent.zeige(schalter.auslastung.formatted(.percent.precision(.fractionLength(0)).locale(.anzeige)))
    }

}

@MainActor
final class LichtEbene: CALayer {
    private let bilder: [CGImage]
    private let stufen = (0..<3).map { _ in CALayer() }

    init(_ bilder: [CGImage], in rahmen: CGRect, ausschnitt: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) {
        self.bilder = bilder
        super.init()
        frame = rahmen
        for stufe in stufen {
            stufe.frame = bounds
            stufe.contentsRect = ausschnitt
            addSublayer(stufe)
        }
        beleuchte(Tageslicht(abendrot: 0, nacht: 0))
    }

    override init(layer: Any) {
        bilder = (layer as! LichtEbene).bilder
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError("nicht vorgesehen") }

    func beleuchte(_ licht: Tageslicht) {
        let deckkraft = [1, licht.abendrot, licht.nacht]
        for (nummer, stufe) in stufen.enumerated() {
            let zuSehen = deckkraft[nummer] > 0 && !deckkraft[(nummer + 1)...].contains(1)
            stufe.opacity = Float(deckkraft[nummer])
            stufe.isHidden = !zuSehen
            stufe.contents = zuSehen ? bilder[nummer] : nil
        }
    }
}

@MainActor
final class VorfeldEbene {
    private let ausschnitt = CALayer()
    private let boden: LichtEbene
    private let flugzeuge = (0..<Hallenplan.bahnen).map { nummer in
        let ebene = CALayer()
        Modelle.flugzeuge[nummer].zeige(0, auf: ebene, bei: .zero)
        return ebene
    }
    private let lichter = (0..<Hallenplan.bahnen).map { _ in
        let ebene = CALayer()
        ebene.contents = Modelle.flugzeuglichter
        ebene.minificationFilter = .trilinear
        return ebene
    }
    private let pfosten: [LichtEbene]
    var ebenen: [CALayer] { [ausschnitt] + pfosten }

    /// Die Fensterfront im Hallenbild, wie in `Modelle/halle.py`.
    private static let fenster = CGRect(x: Modelle.hallenrahmen.minX, y: -97, width: Modelle.hallenrahmen.width, height: 193)
    private static let pfostenlinien = (-14...14).flatMap { (feld: Int) -> [(x: Double, breite: Double)] in
        let x = 600 + Double(feld) * 170
        return [(x, 7), (x + 85, 2.4)]
    }

    init(halle: [CGImage]) {
        // Gerendert ist einen Punkt mehr, oben und unten.
        boden = LichtEbene(Modelle.beiJedemLicht("vorfeld"), in: Self.fenster.insetBy(dx: 0, dy: -1))
        boden.zPosition = -1000
        // Die Pfosten stehen vor den Flugzeugen, also kommt ihr Stück vom Hallenbild noch einmal darüber.
        let rahmen = Modelle.hallenrahmen
        pfosten = Self.pfostenlinien.filter { $0.x > rahmen.minX + 5 && $0.x < rahmen.maxX - 5 }.map { x, breite in
            let ort = CGRect(x: x - breite / 2, y: Self.fenster.minY, width: breite, height: Self.fenster.height)
            let ebene = LichtEbene(halle, in: ort, ausschnitt: CGRect(x: (ort.minX - rahmen.minX) / rahmen.width, y: (ort.minY - rahmen.minY) / rahmen.height,
                                                                      width: ort.width / rahmen.width, height: ort.height / rahmen.height))
            ebene.zPosition = -0.8
            return ebene
        }
        ausschnitt.frame = Self.fenster
        ausschnitt.bounds.origin = Self.fenster.origin
        ausschnitt.masksToBounds = true
        ausschnitt.zPosition = -0.9
        ausschnitt.addSublayer(boden)
        flugzeuge.forEach(ausschnitt.addSublayer)
        for (flugzeug, licht) in zip(flugzeuge, lichter) {
            licht.frame = flugzeug.bounds
            flugzeug.addSublayer(licht)
        }
    }

    func beleuchte(_ licht: Tageslicht) {
        (pfosten + [boden]).forEach { $0.beleuchte(licht) }
        for (ebene, bogen) in zip(flugzeuge, Modelle.flugzeuge) { ebene.contents = Modelle.getoent(bogen.bild, licht) }
        lichter.forEach { $0.opacity = Float(max(licht.abendrot * 0.7, licht.nacht)) }
    }

    func zeige(_ simulation: Simulation) {
        for (nummer, ebene) in flugzeuge.enumerated() {
            let flugzeug = simulation.flugzeug(nummer)
            ebene.isHidden = flugzeug == nil
            guard let flugzeug else { continue }
            ebene.position = CGPoint(x: flugzeug.ort.x, y: flugzeug.ort.y - flugzeug.hoehe)
            ebene.zPosition = flugzeug.ort.y
            ebene.contentsRect = Modelle.flugzeuge[nummer].ausschnitt(Modelle.lage(flugzeug))
            lichter[nummer].contentsRect = ebene.contentsRect
        }
    }
}

@MainActor
final class BahnEbene {
    let ebenen: [CALayer]
    private let tafel: Bahntafel
    private let ueberlauf: Ueberlauf
    private let lichter: [CAShapeLayer]

    init(_ nummer: Int, kerne: Int) {
        let baender = (0...Hallenplan.reihen).map { reihe in
            let ebene = CALayer()
            let ecke = Hallenplan.punkt(nummer, quer: 0, tief: Double(reihe) * Hallenplan.reihentiefe)
            Modelle.baender.zeige(nummer * 3 + (reihe == Hallenplan.reihen ? 2 : reihe % 2), auf: ebene, bei: ecke)
            ebene.zPosition = ecke.y + 1
            return ebene
        }
        lichter = (0..<Hallenplan.reihen).map { reihe in
            let ecken = [(0, 0), (Hallenplan.bahnbreite, 0), (Hallenplan.bahnbreite, 1), (0, 1)].map {
                Hallenplan.punkt(nummer, quer: $0.0, tief: (Double(reihe) + $0.1) * Hallenplan.reihentiefe)
            }
            let boden = CGMutablePath()
            boden.addLines(between: ecken)
            let licht = CAShapeLayer()
            licht.path = boden
            licht.fillColor = Farben.bahnen[nummer].cgColor
            licht.opacity = 0
            licht.zPosition = ecken[0].y + 2
            return licht
        }

        let bahnende = Double(Hallenplan.reihen) * Hallenplan.reihentiefe
        tafel = Bahntafel(nummer, bei: CGPoint(x: Hallenplan.punkt(nummer, quer: Hallenplan.bahnbreite / 2, tief: bahnende).x, y: Hallenplan.bahnBeginn + bahnende + 92), kerne: kerne)
        // Am geschlossenen Stück des letzten Bands, neben dem Eingang.
        ueberlauf = Ueberlauf(Hallenplan.punkt(nummer, quer: (Hallenplan.durchgang(vor: Hallenplan.reihen).upperBound + Hallenplan.bahnbreite) / 2, tief: bahnende), Farben.bahnen[nummer])
        ebenen = baender + lichter + [tafel.ebene, ueberlauf.ebene]
    }

    var schild: (ebene: CALayer, teil: CGRect) { (tafel.ebene, CGRect(x: 5, y: 6, width: 142, height: 68)) }

    func leuchte(_ staerke: Float) {
        for licht in lichter where licht.opacity != staerke { licht.opacity = staerke }
    }

    func zeige(_ bahn: Simulation.Bahn) {
        tafel.zeige(bahn)
        ueberlauf.zeige(bahn.ohnePlatz)
    }
}

/// Steht vor dem Eingang einer Bahn: wie viele anstehen, wer das ist und wie viele Kerne er bekommt.
@MainActor
private final class Bahntafel {
    let ebene = CALayer()
    private let anzahl: Beschriftung
    private let zeichen = CALayer()
    private let name: Beschriftung
    private let verbrauch: Beschriftung
    private let schildkroete = CALayer()
    private let balken = CALayer()
    private let kerne: Int

    /// Der schwarze Teil und das Farbfeld im Bild, wie in `Modelle/einrichtung.py`.
    private static let glas = CGRect(x: 61, y: 11, width: 81, height: 58), farbfeld = CGRect(x: 9.5, y: 11, width: 43, height: 58)

    init(_ nummer: Int, bei fuss: CGPoint, kerne: Int) {
        self.kerne = kerne
        Modelle.schilder.zeige(nummer, auf: ebene, bei: fuss)
        // Vor allen, die hinter den Bändern zum Eingang gehen.
        ebene.zPosition = fuss.y - 65

        anzahl = Beschriftung(Self.farbfeld, groesse: 25, dicke: .heavy, farbe: Farben.tinte, ausrichtung: .center)
        zeichen.bounds.size = Bilder.schildzeichenGroesse
        zeichen.minificationFilter = .trilinear
        name = Beschriftung(Self.glas, groesse: 16, dicke: .bold, farbe: .white)
        name.truncationMode = .end
        verbrauch = Beschriftung(CGRect(x: Self.glas.minX, y: 43, width: Self.glas.width, height: 15), groesse: 12, dicke: .semibold, farbe: NSColor(white: 1, alpha: 0.78))

        schildkroete.frame = CGRect(origin: CGPoint(x: Self.glas.maxX - 17, y: 40.5), size: Bilder.tempoGroesse)
        schildkroete.contents = Bilder.langsam
        schildkroete.minificationFilter = .trilinear

        // Ein Feld je Kern des Macs, gefüllt nach Verbrauch.
        let leiste = CALayer(), felder = CAShapeLayer(), weg = CGMutablePath()
        leiste.frame = CGRect(x: Self.glas.minX, y: 60, width: Self.glas.width, height: 5)
        leiste.backgroundColor = CGColor(gray: 1, alpha: 0.16)
        let breite = leiste.bounds.width / Double(kerne), luecke = min(1.6, breite * 0.25)
        for kern in 0..<kerne { weg.addRect(CGRect(x: Double(kern) * breite, y: 0, width: breite - luecke, height: 5)) }
        felder.path = weg
        leiste.mask = felder
        balken.anchorPoint = .zero
        balken.bounds.size.height = 5
        balken.backgroundColor = Farben.bahnen[nummer].cgColor
        leiste.addSublayer(balken)
        [anzahl, zeichen, name, verbrauch, schildkroete, leiste].forEach(ebene.addSublayer)
    }

    func zeige(_ bahn: Simulation.Bahn) {
        ebene.isHidden = bahn.gruppe == nil
        guard let gruppe = bahn.gruppe else { return }
        let zahl = "\(bahn.wollenRechnen)"
        anzahl.isHidden = bahn.boardingBeendet
        if anzahl.zeige(zahl) {
            let groesse = zahl.count > 2 ? 19.0 : 25
            anzahl.stelle(groesse)
            anzahl.frame.origin.y = 31 - groesse * 0.62
        }
        zeichen.contents = bahn.boardingBeendet ? Bilder.abflug : Bilder.anstehende
        zeichen.position = CGPoint(x: Self.farbfeld.midX, y: bahn.boardingBeendet ? Self.farbfeld.midY : 56)
        benenne(gruppe.titel)
        verbrauch.zeige(bahn.boardingBeendet ? wort(de: "geschlossen", en: "closed") : bahn.verbrauch.alsKerne)
        schildkroete.isHidden = !bahn.stehtHinten
        balken.bounds.size.width = Self.glas.width * min(1, bahn.verbrauch / Double(kerne))
    }

    /// So groß wie möglich in einer Zeile, sonst in zwei kleineren. Getrennt wird nur zwischen Wörtern.
    private func benenne(_ titel: String) {
        guard name.zeige(titel) else { return }
        let platz = Self.glas.width, zweizeilig = 12.5
        let breitestes = titel.split(separator: " ").map { name.breite(String($0), zweizeilig) }.max() ?? 0
        let inEinerZeile = [16, 15, 14, 13].first { name.breite(titel, $0) <= platz } ?? (titel.contains(" ") ? nil : max(9.5, zweizeilig * platz / breitestes))
        let groesse = inEinerZeile ?? max(9.5, min(zweizeilig, zweizeilig * platz / breitestes))
        name.stelle(groesse)
        name.isWrapped = inEinerZeile == nil
        name.frame = CGRect(x: Self.glas.minX, y: inEinerZeile == nil ? 11.5 : 26 - groesse * 0.62, width: platz + 3, height: inEinerZeile == nil ? 31 : 20)
    }
}

/// Wer hinter einer vollen Bahn wartet, hängt als Zahl am letzten Band.
@MainActor
private final class Ueberlauf {
    let ebene = CALayer()
    private let zahl = Beschriftung(CGRect(x: 0, y: 1.5, width: 0, height: 17), groesse: 13, dicke: .heavy, farbe: Farben.tinte, ausrichtung: .center)

    init(_ ort: CGPoint, _ farbe: NSColor) {
        ebene.position = CGPoint(x: ort.x, y: ort.y - 19)
        ebene.zPosition = ort.y + 1.5
        ebene.bounds.size.height = 19
        ebene.backgroundColor = farbe.cgColor
        ebene.cornerRadius = 5
        ebene.addSublayer(zahl)
    }

    func zeige(_ anzahl: Int) {
        ebene.isHidden = anzahl == 0
        let text = "+\(anzahl)"
        guard zahl.zeige(text) else { return }
        ebene.bounds.size.width = (zahl.breite(text, 13) + 13).rounded()
        zahl.frame.size.width = ebene.bounds.width
    }
}

extension Locale {
    static let anzeige = Locale(identifier: wort(de: "de_DE", en: "en_US"))
}

extension Date {
    var alsUhrzeit: String { formatted(FormatStyle(date: .omitted, time: .shortened, locale: .anzeige)) }
}

extension Double {
    private static let stil = FloatingPointFormatStyle<Double>(locale: .anzeige).precision(.fractionLength(0...1))

    var alsZahl: String { formatted(Self.stil) }

    var alsKerne: String {
        let zahl = alsZahl
        return zahl == "1" ? wort(de: "1 Kern", en: "1 core") : wort(de: "\(zahl) Kerne", en: "\(zahl) cores")
    }
}
