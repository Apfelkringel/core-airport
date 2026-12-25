#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Laufwege

/// Maße und Wege der Halle, Ursprung oben links. Oben stehen die Schalter mit den Toren dahinter, darunter die Bahnen.
/// Maße und Wege innerhalb der Bahnen kommen aus `Laufwege/laufwege.rt`, wo bewiesen ist, dass niemand ein Band kreuzt.
public enum Hallenplan {
    public static let bahnen = 7
    public static let groesse = CGSize(width: 1200, height: 820)
    public static let vorfeld = 96.0
    public static let wandkante = 190.0
    public static let bahnBeginn = 396.0
    private static let masse = laufweg_masse()
    static let platzbreite = Double(masse.platzbreite)
    public static let reihentiefe = Double(masse.reihentiefe)
    public static let reihen = Int(masse.reihen)
    static let plaetze = Int(masse.je_reihe) * reihen
    public static let bahnbreite = Double(masse.breite)
    static let durchgangsbreite = Double(masse.durchgang)
    public static let bahnabstand = Double(masse.bahnabstand)
    public static let schraege = 0.2
    /// Die Halle ist von schräg oben zu sehen (35°). In die Tiefe ist auf dem Bild alles kürzer als am Boden.
    public static let stauchung = 0.574

    static func abstand(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, (a.y - b.y) / stauchung) }

    private static let schalterlinie = 244.0
    private static let haltelinie = 294.0

    /// `quer` ab der linken Kante der Bahn, `tief` ab ihrem vorderen Ende.
    public static func punkt(_ bahn: Int, quer: Double, tief: Double) -> CGPoint {
        CGPoint(x: 128 + Double(bahn) * bahnabstand + quer - schraege * tief, y: bahnBeginn + tief)
    }

    private static func punkt(_ bahn: Int, _ ort: Ort) -> CGPoint { punkt(bahn, quer: Double(ort.quer), tief: Double(ort.tief)) }

    public static func bahn(bei ort: CGPoint) -> Int? {
        guard ort.y > bahnBeginn - 40 else { return nil }
        let quer = ort.x - punkt(0, quer: -12, tief: max(0, ort.y - bahnBeginn)).x
        return quer >= 0 && quer < Double(bahnen) * bahnabstand ? Int(quer / bahnabstand) : nil
    }

    static func istZwischenBaendern(_ ort: CGPoint) -> Bool {
        let tief = ort.y - bahnBeginn, quer = ort.x - punkt(0, quer: 0, tief: tief).x
        return (0...Double(reihen) * reihentiefe).contains(tief) && quer >= 0 && quer.truncatingRemainder(dividingBy: bahnabstand) <= bahnbreite
    }

    public static func schalter(_ nummer: Int, von anzahl: Int) -> CGPoint {
        CGPoint(x: 60 + schalterabstand(anzahl) * (Double(nummer) + 0.5), y: schalterlinie)
    }

    public static func tor(_ nummer: Int, von anzahl: Int) -> CGPoint {
        CGPoint(x: schalter(nummer, von: anzahl).x + schalterabstand(anzahl) / 2, y: wandkante)
    }

    public static func schalterabstand(_ anzahl: Int) -> Double { 1070 / Double(max(1, anzahl)) }

    public static func durchgang(vor reihe: Int) -> ClosedRange<Double> {
        reihe.isMultiple(of: 2) ? 0...durchgangsbreite : (bahnbreite - durchgangsbreite)...bahnbreite
    }

    static let bahnwege = (0..<bahnen).map { bahn in
        let schritte = (0..<UInt32(plaetze)).reversed().map(laufweg_vorruecken) + [laufweg_hinaus()]
        return Strecke(([schritte[0].von] + schritte.map(\.nach)).map { punkt(bahn, $0) })
    }

    static func stelle(_ platz: Int, in bahn: Int) -> Double { bahnwege[bahn].laengen[plaetze - platz] }

    /// Erst quer hinter allen vorbei, die vor anderen Schaltern warten, dann gerade hoch.
    static func zumSchalter(_ schalter: CGPoint) -> [CGPoint] { [CGPoint(x: schalter.x, y: haltelinie + 34), CGPoint(x: schalter.x, y: haltelinie), schalter] }

    static func haltepunkt(_ weg: Strecke) -> Double { weg.laengen[weg.laengen.count - 2] }
    /// Wie weit ein Aufgerufener noch zwischen den Bändern geht. Negativ, sobald er draußen ist.
    static func bisHinaus(_ person: Person) -> Double { person.strecke.laengen[person.strecke.laengen.count - 4] - person.stelle }

    static func zurueck(_ nummer: Int, von anzahl: Int, zu bahn: Int) -> Strecke {
        let schalter = schalter(nummer, von: anzahl)
        let links = schalter.x - schalterabstand(anzahl) / 2
        return Strecke([schalter, CGPoint(x: links, y: schalterlinie + 32), CGPoint(x: links, y: haltelinie + 38),
                        punkt(bahn, laufweg_zurueck(0).von), punkt(bahn, laufweg_zurueck(1).von), eingang(bahn)])
    }

    static func umzug(von stelle: Double, in bahn: Int, nach neue: Int) -> Strecke {
        let eingaenge = [bahn, neue].map(eingang)
        guard stelle > einfaedeln else { return Strecke([bahnwege[bahn].ort(stelle)] + eingaenge) }
        let weg = bahnwege[bahn]
        return Strecke([weg.ort(stelle)] + zip(weg.punkte, weg.laengen).filter { $1 < stelle && $1 > einfaedeln }.map(\.0).reversed() + eingaenge)
    }

    static let einfaedeln = Double(laufweg_vorruecken(UInt32(plaetze - 1)).von.tief - laufweg_zurueck(1).nach.tief) * hypot(1, schraege)
    /// So weit vor dem Eingang wartet, wer zurückkommt: noch im Gang, damit dahinter jeder vorbeikann.
    static let wartepunkt = 70.0
    /// So viele warten im Gang, ohne dass sich die Reihe bis vor die Schalter staut.
    static let platzImGang = 10
    /// Hier biegt ein Rückkehrer in den Gang neben seiner Bahn ein. Dort begegnet ihm niemand mehr.
    static func amGang(_ weg: Strecke) -> Double { weg.laengen[3] }
    private static func eingang(_ bahn: Int) -> CGPoint { punkt(bahn, laufweg_zurueck(1).nach) }

    static func durchsTor(_ nummer: Int, von anzahl: Int) -> Strecke {
        let tor = tor(nummer, von: anzahl)
        return Strecke([schalter(nummer, von: anzahl), CGPoint(x: tor.x, y: schalterlinie - 14), CGPoint(x: tor.x, y: tor.y - 6)])
    }
}

struct Strecke: Sendable {
    let punkte: [CGPoint]
    let laengen: [Double]

    var laenge: Double { laengen[laengen.count - 1] }

    init(_ punkte: [CGPoint]) {
        self.punkte = punkte
        var laengen = [0.0]
        for (a, b) in zip(punkte, punkte.dropFirst()) { laengen.append(laengen[laengen.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
        self.laengen = laengen
    }

    func ort(_ stelle: Double) -> CGPoint {
        guard let ende = laengen.firstIndex(where: { $0 > stelle }) else { return punkte[punkte.count - 1] }
        guard ende > 0 else { return punkte[0] }
        let a = punkte[ende - 1], b = punkte[ende]
        let anteil = (stelle - laengen[ende - 1]) / (laengen[ende] - laengen[ende - 1])
        return CGPoint(x: a.x + (b.x - a.x) * anteil, y: a.y + (b.y - a.y) * anteil)
    }

    func richtung(_ stelle: Double) -> CGVector {
        let ende = max(1, laengen.firstIndex { $0 > stelle } ?? punkte.count - 1)
        return CGVector(dx: punkte[ende].x - punkte[ende - 1].x, dy: punkte[ende].y - punkte[ende - 1].y)
    }

    func ab(_ stelle: Double, dann weitere: [CGPoint] = []) -> Strecke {
        Strecke([ort(stelle)] + zip(punkte, laengen).filter { $1 > stelle }.map(\.0) + weitere)
    }

    func zurueck(von stelle: Double) -> Strecke {
        Strecke([ort(stelle)] + zip(punkte, laengen).filter { $1 < stelle }.map(\.0).reversed())
    }
}
