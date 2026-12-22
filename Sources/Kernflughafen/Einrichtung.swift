import AppKit
import Flughafen

@MainActor
final class Beschriftung: CATextLayer {
    init(_ rahmen: CGRect, groesse: CGFloat, dicke: NSFont.Weight, farbe: NSColor, ausrichtung: CATextLayerAlignmentMode = .left) {
        super.init()
        frame = rahmen
        font = NSFont.monospacedDigitSystemFont(ofSize: groesse, weight: dicke)
        fontSize = groesse
        foregroundColor = farbe.cgColor
        alignmentMode = ausrichtung
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("nicht vorgesehen") }

    func zeige(_ text: String) {
        // Auch derselbe Text würde sonst neu gezeichnet.
        if string as? String != text { string = text }
    }
}

@MainActor
final class SchalterEbene {
    private let theke = CALayer()
    private let spiegelung = CALayer()
    private let tor = CALayer()
    private let prozent: Beschriftung
    private let balken = CALayer()
    private let bogen: Modelle.Bogen
    private var haltung: Modelle.Haltung?

    var ebenen: [CALayer] { [tor, spiegelung, theke] }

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

        let tafel = CALayer()
        Modelle.schilder.zeige(Hallenplan.bahnen, auf: tafel, bei: CGPoint(x: 62, y: 24))
        let zahl = Beschriftung(CGRect(x: 26, y: 29, width: 24, height: 20), groesse: 15, dicke: .heavy, farbe: Farben.gelb)
        zahl.zeige("\(nummer + 1)")
        prozent = Beschriftung(CGRect(x: 66, y: 31, width: 38, height: 18), groesse: 11.5, dicke: .semibold, farbe: .white, ausrichtung: .right)
        let tempo = CALayer()
        tempo.frame = CGRect(origin: CGPoint(x: 47, y: 28), size: Bilder.tempoGroesse)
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
    private let schild = CALayer()
    private let name: Beschriftung
    private let anzahl: Beschriftung
    private let kerne: Beschriftung
    private let draussen: Beschriftung
    private let lichter: [CAShapeLayer]

    init(_ nummer: Int) {
        let baender = (0...Hallenplan.reihen).map { reihe in
            let ebene = CALayer()
            let ecke = Hallenplan.punkt(nummer, quer: 0, tief: Double(reihe) * Hallenplan.reihentiefe)
            Modelle.baender.zeige(nummer * 3 + (reihe == Hallenplan.reihen ? 2 : reihe % 2), auf: ebene, bei: ecke)
            ebene.zPosition = ecke.y + 1
            return ebene
        }

        let fuss = Hallenplan.punkt(nummer, quer: 96, tief: Double(Hallenplan.reihen) * Hallenplan.reihentiefe + 74)
        Modelle.schilder.zeige(nummer, auf: schild, bei: fuss)
        schild.zPosition = fuss.y - 47
        name = Beschriftung(CGRect(x: 16, y: 9.5, width: 104, height: 16), groesse: 12.5, dicke: .bold, farbe: Farben.tinte)
        name.truncationMode = .end
        anzahl = Beschriftung(CGRect(x: 16, y: 27.5, width: 50, height: 25), groesse: 20, dicke: .heavy, farbe: .white)
        kerne = Beschriftung(CGRect(x: 52, y: 34, width: 63, height: 16), groesse: 11.5, dicke: .medium, farbe: NSColor(white: 1, alpha: 0.72), ausrichtung: .right)
        [name, anzahl, kerne].forEach(schild.addSublayer)
        draussen = Beschriftung(CGRect(x: fuss.x - 55, y: fuss.y + 3, width: 110, height: 16), groesse: 12, dicke: .semibold, farbe: .white)
        draussen.zPosition = schild.zPosition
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
        ebenen = baender + lichter + [schild, draussen]
    }

    func schreibe(in schrift: NSColor) { draussen.foregroundColor = schrift.cgColor }

    func leuchte(_ staerke: Float) {
        for licht in lichter where licht.opacity != staerke { licht.opacity = staerke }
    }

    func zeige(_ bahn: Simulation.Bahn) {
        schild.isHidden = bahn.gruppe == nil
        name.zeige(bahn.boardingBeendet ? wort(de: "Geschlossen", en: "Closed") : bahn.gruppe?.titel ?? "")
        anzahl.zeige(bahn.boardingBeendet ? "" : "\(bahn.wollenRechnen)")
        kerne.zeige(bahn.boardingBeendet ? "" : bahn.verbrauch.alsKerne)
        draussen.zeige(bahn.ohnePlatz > 0 ? wort(de: "+\(bahn.ohnePlatz) draußen", en: "+\(bahn.ohnePlatz) outside") : "")
    }
}

extension Locale {
    static let anzeige = Locale(identifier: wort(de: "de_DE", en: "en_US"))
}

extension Double {
    private static let stil = FloatingPointFormatStyle<Double>(locale: .anzeige).precision(.fractionLength(0...1))

    var alsZahl: String { formatted(Self.stil) }

    var alsKerne: String {
        let zahl = alsZahl
        return zahl == "1" ? wort(de: "1 Kern", en: "1 core") : wort(de: "\(zahl) Kerne", en: "\(zahl) cores")
    }
}
