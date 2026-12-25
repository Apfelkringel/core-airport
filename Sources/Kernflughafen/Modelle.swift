import Flughafen
import Foundation

/// Bilder aus Blender, gerendert von `Modelle/rendern.sh`. Zellen und Fußpunkte müssen dort und hier gleich sein.
@MainActor
enum Modelle {
    struct Bogen {
        let bild: Bild
        let zelle: CGSize
        let fuss: CGPoint
        var spalten = 1
        var zeilen = 1

        func ausschnitt(_ nummer: Int) -> CGRect {
            let (zeile, spalte) = nummer.quotientAndRemainder(dividingBy: spalten)
            return CGRect(x: Double(spalte) / Double(spalten), y: Double(zeile) / Double(zeilen),
                          width: 1 / Double(spalten), height: 1 / Double(zeilen))
        }
    }

    enum Haltung: Int {
        case wach, holtAus, oben, senkt, drueckt, hebt, schlaeft

        static func stempelt(_ anteil: Double) -> Haltung {
            let ablauf: [Haltung] = [.holtAus, .oben, .oben, .senkt, .drueckt, .drueckt, .hebt]
            let stelle = Int((anteil - 0.86) / 0.14 * Double(ablauf.count))
            return anteil > 0.86 && stelle < ablauf.count ? ablauf[stelle] : .wach
        }
    }

    /// Je Blatt ein anderer Mensch, an benachbarten Schaltern nie derselbe.
    static let schalter = (0..<5).map {
        Bogen(bild: lade("schalter-\($0).png"), zelle: CGSize(width: 124, height: 132), fuss: CGPoint(x: 62, y: 124), spalten: 4, zeilen: 2)
    }
    static let koffer = Bogen(bild: lade("koffer.png"), zelle: CGSize(width: 48, height: 48), fuss: CGPoint(x: 24, y: 32), spalten: 4, zeilen: 4)
    static let flugzeuge = (0..<Hallenplan.bahnen).map {
        Bogen(bild: lade("flugzeug-\($0).png"), zelle: CGSize(width: 176, height: 140), fuss: CGPoint(x: 88, y: 90), spalten: 5, zeilen: 3)
    }
    static func lage(_ flugzeug: Flugzeug) -> Int { Int((flugzeug.kurs * 11 + flugzeug.neigung * 3).rounded()) }
    static let tor = Bogen(bild: lade("tor.png"), zelle: CGSize(width: 52, height: 84), fuss: CGPoint(x: 26, y: 78))
    static let baender = Bogen(bild: lade("baender.png"), zelle: CGSize(width: 160, height: 100), fuss: CGPoint(x: 24, y: 32), spalten: 3, zeilen: Hallenplan.bahnen)
    static let schilder = Bogen(bild: lade("schilder.png"), zelle: CGSize(width: 156, height: 84), fuss: CGPoint(x: 78, y: 74), spalten: 4, zeilen: 2)

    private static let geister = reisende("geister")
    static let menschen = (0..<Hallenplan.bahnen).map { reisende("\($0)") }
    private static func reisende(_ name: String) -> Bogen {
        Bogen(bild: lade("reisende-\(name).png"), zelle: CGSize(width: 52, height: 40), fuss: CGPoint(x: 18, y: 33), spalten: 13, zeilen: 5)
    }
    static func reisende(_ figur: Figur) -> Bogen { figur.istGeist ? geister : menschen[figur.jacke] }

    /// 0 schaut zum Schalter, dann im Uhrzeigersinn.
    static func blick(nach richtung: CGVector, von richtungen: Int = 8) -> Int {
        let winkel = atan2(richtung.dx, -richtung.dy / Hallenplan.stauchung) / (2 * .pi)
        return (Int((winkel * Double(richtungen)).rounded()) + richtungen) % richtungen
    }

    static func schritt(_ takt: Double, blick: Int) -> Int { 1 + blick * 8 + Int(takt * 8) % 8 }

    /// So stark spiegelt der polierte Boden, was auf ihm steht.
    static let spiegelung: Float = 0.3

    static let hallenrahmen = CGRect(x: -420, y: -200, width: 2040, height: 1100)
}
