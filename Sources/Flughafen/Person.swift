import CoreGraphics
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
    private var tempo = 0.0
    private var blendetEin: Bool
    private var blendetAus = false

    static let hoechsttempo = 170.0
    private static let beschleunigung = 420.0

    public var id: Figur.ID { figur.id }
    public var ort: CGPoint { strecke.ort(stelle) }
    public var richtung: CGVector { strecke.richtung(stelle) }
    public var deckkraft: Double {
        let ein = blendetEin ? stelle / 25 : 1
        let aus = blendetAus ? nochZuGehen / 25 : 1
        return max(0, min(1, ein, aus))
    }
    var nochZuGehen: Double { strecke.laenge - stelle }
    var istAmZiel: Bool { nochZuGehen < 0.5 }

    init(_ figur: Figur, auf strecke: Strecke, bei stelle: Double = 0) {
        self.figur = figur
        self.strecke = strecke
        self.stelle = stelle
        blendetEin = stelle == 0
    }

    mutating func laufe(bis ziel: Double, _ dauer: Double) {
        if ansage != nil { ansageAlter += dauer }
        let rest = max(0, min(ziel, strecke.laenge) - stelle)
        tempo = min(Self.hoechsttempo, tempo + Self.beschleunigung * dauer, (2 * Self.beschleunigung * rest).squareRoot())
        let schritt = min(rest, tempo * dauer)
        if schritt < 0.01 { tempo = 0 }
        stelle += schritt
        gelaufen += schritt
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
        blendetEin = false
        blendetAus = hinaus
    }
}
