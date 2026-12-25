#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

public struct Figur: Identifiable, Sendable {
    public let id: Int
    public let bahn: Int
    public let jacke: Int
    public let istGeist: Bool
    public let programm: Programm
    public let speicherGB: Double

    /// Ab so viel Gigabyte je Prozess ist Gepäck dabei.
    static let kofferAb = 0.5
    /// 0 heißt ohne Koffer. Mehr Speicher macht ihn größer, aber nie so groß wie einen Menschen.
    public var koffer: Double { speicherGB < Self.kofferAb ? 0 : min(1.5, pow(speicherGB / Self.kofferAb, 0.2)) }
}

public enum Ansage: CaseIterable, Sendable {
    case nochmal, fertig, pause
}

extension Figur {
    func umgezogen(nach bahn: Int) -> Figur { Figur(id: id, bahn: bahn, jacke: jacke, istGeist: istGeist, programm: programm, speicherGB: speicherGB) }
}

public struct Person: Identifiable, Sendable {
    public private(set) var figur: Figur
    public private(set) var gelaufen = 0.0
    public var schwung: Double { tempo / Self.hoechsttempo }
    public private(set) var ansage: Ansage?
    public private(set) var ansageAlter = 0.0

    private(set) var strecke: Strecke
    private(set) var stelle: Double
    /// Hier will er am Ende stehen, auch wenn ihn gerade ein Vordermann aufhält.
    private(set) var ziel = 0.0
    /// Das letzte Stück ist frei: vom Gang in die Bahn oder von der Haltelinie an den Schalter.
    var darfWeiter = false
    private var tempo = 0.0
    /// Wo der Koffer steht, von oben gesehen: 0 ist rechts, π/2 hinter dem, der zum Schalter schaut.
    private var kofferwinkel = Double.pi / 2
    private var blendetEin: Bool
    private var blendetAus = false

    static let hoechsttempo = 170.0
    private static let beschleunigung = 420.0
    static let bremsweg = hoechsttempo * hoechsttempo / (2 * beschleunigung)
    private static let halbeBreite = 12.0
    /// Halbe Breite des kleinsten Koffers.
    static let halberKoffer = 4.8
    /// Hinter dem Rucksack ist noch Platz für den größten.
    private static let zugstange = 17.0

    public var id: Figur.ID { figur.id }
    public var ort: CGPoint { strecke.ort(stelle) }
    public var richtung: CGVector { strecke.richtung(stelle) }
    public var deckkraft: Double {
        let ein = blendetEin ? stelle / 25 : 1
        let aus = blendetAus ? nochZuGehen / 25 : 1
        return max(0, min(1, ein, aus))
    }
    /// Der Platz des Koffers, gemessen vom Menschen aus.
    public var kofferplatz: CGVector { CGVector(dx: cos(kofferwinkel) * Self.zugstange, dy: sin(kofferwinkel) * Self.zugstange * Hallenplan.stauchung) }
    var koffer: CGPoint? { figur.koffer == 0 ? nil : CGPoint(x: ort.x + kofferplatz.dx, y: ort.y + kofferplatz.dy) }

    /// Mensch und Koffer brauchen beide Platz.
    func beruehrt(_ andere: Person, luft: Double = 0) -> Bool {
        let hier = ort, dort = andere.ort, abstand = Hallenplan.abstand(hier, dort)
        guard abstand < 80 else { return false }
        func trifft(_ koffer: CGPoint?, _ groesse: Double, _ ziel: CGPoint, _ radius: Double) -> Bool {
            koffer.map { Hallenplan.abstand($0, ziel) < Self.halberKoffer * groesse + radius + luft } ?? false
        }
        let meiner = koffer, seiner = andere.koffer
        return abstand < 2 * Self.halbeBreite + luft
            || trifft(meiner, figur.koffer, dort, Self.halbeBreite) || trifft(seiner, andere.figur.koffer, hier, Self.halbeBreite)
            || seiner.map { trifft(meiner, figur.koffer, $0, Self.halberKoffer * andere.figur.koffer) } ?? false
    }

    var nochZuGehen: Double { strecke.laenge - stelle }
    var istAmZiel: Bool { nochZuGehen < 0.5 }

    init(_ figur: Figur, auf strecke: Strecke, bei stelle: Double = 0) {
        self.figur = figur
        self.strecke = strecke
        self.stelle = stelle
        blendetEin = stelle == 0
        ziel = stelle
    }

    mutating func nimmVor(_ ziel: Double) { self.ziel = ziel }

    mutating func laufe(bis ziel: Double, will: Double? = nil, _ dauer: Double) {
        self.ziel = will ?? ziel
        if ansage != nil { ansageAlter += dauer }
        let rest = max(0, min(ziel, strecke.laenge) - stelle)
        tempo = min(Self.hoechsttempo, tempo + Self.beschleunigung * dauer, (2 * Self.beschleunigung * rest).squareRoot())
        let schritt = min(rest, tempo * dauer)
        if schritt < 0.01 { tempo = 0 }
        stelle += schritt
        gelaufen += schritt
        zieheKoffer(dauer, steht: schritt < 0.01)
    }

    /// Unterwegs rollt er hinterher, im Stehen kommt er hinter den Rücken. Zwischen den Bändern bleibt er immer dort, denn neben jedem steht schon der Nächste.
    private mutating func zieheKoffer(_ dauer: Double, steht: Bool) {
        guard figur.koffer > 0, !steht || abs(kofferwinkel - .pi / 2) > 0.001 else { return }
        let richtung = richtung
        let soll = steht || Hallenplan.istZwischenBaendern(ort) ? .pi / 2 : atan2(-richtung.dy / Hallenplan.stauchung, -richtung.dx)
        kofferwinkel += remainder(soll - kofferwinkel, 2 * .pi) * (1 - exp(-9 * dauer))
    }

    mutating func sage(_ neu: Ansage?) {
        ansage = neu
        ansageAlter = 0
    }

    mutating func zieheUm(nach bahn: Int, auf weg: Strecke) {
        figur = figur.umgezogen(nach: bahn)
        ansage = nil
        biegeAb(auf: weg)
    }

    mutating func biegeAb(auf neu: Strecke, bei neueStelle: Double = 0, hinaus: Bool = false) {
        strecke = neu
        stelle = neueStelle
        ziel = neu.laenge
        darfWeiter = false
        blendetEin = false
        blendetAus = hinaus
    }
}
