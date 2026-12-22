import AppKit
import Flughafen

/// Bilder aus Blender, gerendert von `Modelle/rendern.sh`. Zellen und Fußpunkte müssen dort und hier gleich sein.
@MainActor
enum Modelle {
    struct Bogen {
        let bild: CGImage
        let zelle: CGSize
        let fuss: CGPoint
        var spalten = 1
        var zeilen = 1

        /// Derselbe Bogen, wie ihn der polierte Boden zurückwirft.
        @MainActor var gespiegelt: Bogen { Bogen(bild: Spiegel.weich(self), zelle: zelle, fuss: fuss, spalten: spalten, zeilen: zeilen) }

        func ausschnitt(_ nummer: Int) -> CGRect {
            let (zeile, spalte) = nummer.quotientAndRemainder(dividingBy: spalten)
            return CGRect(x: Double(spalte) / Double(spalten), y: Double(zeile) / Double(zeilen),
                          width: 1 / Double(spalten), height: 1 / Double(zeilen))
        }

        @MainActor func zeige(_ nummer: Int, auf ebene: CALayer, bei ort: CGPoint) {
            ebene.anchorPoint = CGPoint(x: fuss.x / zelle.width, y: fuss.y / zelle.height)
            ebene.bounds.size = zelle
            ebene.position = ort
            ebene.contents = bild
            ebene.contentsRect = ausschnitt(nummer)
            ebene.minificationFilter = .trilinear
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
    static let koffer = Bogen(bild: lade("koffer.png"), zelle: CGSize(width: 56, height: 54), fuss: CGPoint(x: 28, y: 36), spalten: 4, zeilen: 2)
    static let flugzeuglichter = Spiegel.mitSchein(lade("flugzeug-licht.png"))
    static let flugzeuge = (0..<Hallenplan.bahnen).map {
        Bogen(bild: lade("flugzeug-\($0).png"), zelle: CGSize(width: 176, height: 140), fuss: CGPoint(x: 88, y: 90), spalten: 5, zeilen: 3)
    }
    static func getoent(_ bild: CGImage, _ licht: Tageslicht) -> CGImage {
        guard licht.abendrot > 0, let c = CGContext(data: nil, width: bild.width, height: bild.height, bitsPerComponent: 8, bytesPerRow: 0,
                                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return bild }
        let ganz = CGRect(x: 0, y: 0, width: bild.width, height: bild.height)
        c.draw(bild, in: ganz)
        c.setBlendMode(.sourceAtop)
        c.setFillColor(CGColor(srgbRed: 0.93, green: 0.42, blue: 0.24, alpha: 0.24 * licht.abendrot * (1 - licht.nacht)))
        c.fill(ganz)
        c.setFillColor(CGColor(srgbRed: 0.05, green: 0.08, blue: 0.2, alpha: 0.34 * licht.nacht))
        c.fill(ganz)
        return c.makeImage() ?? bild
    }
    static func lage(_ flugzeug: Flugzeug) -> Int { Int((flugzeug.kurs * 11 + flugzeug.neigung * 3).rounded()) }
    static let tor = Bogen(bild: lade("tor.png"), zelle: CGSize(width: 52, height: 84), fuss: CGPoint(x: 26, y: 78))
    static let baender = Bogen(bild: lade("baender.png"), zelle: CGSize(width: 160, height: 100), fuss: CGPoint(x: 24, y: 32), spalten: 3, zeilen: Hallenplan.bahnen)
    static let schilder = Bogen(bild: lade("schilder.png"), zelle: CGSize(width: 130, height: 64), fuss: CGPoint(x: 65, y: 54), spalten: 4, zeilen: 2)

    private static let geister = reisende("geister")
    private static let menschen = (0..<Hallenplan.bahnen).map { reisende("\($0)") }
    private static func reisende(_ name: String) -> Bogen {
        Bogen(bild: lade("reisende-\(name).png"), zelle: CGSize(width: 52, height: 40), fuss: CGPoint(x: 18, y: 33), spalten: 13, zeilen: 5)
    }
    private static let menschenImBoden = menschen.map(\.gespiegelt)
    static let kofferImBoden = koffer.gespiegelt
    static let schalterImBoden = schalter.map(\.gespiegelt)
    static func imBoden(_ figur: Figur) -> Bogen { menschenImBoden[figur.jacke] }
    static func reisende(_ figur: Figur) -> Bogen { figur.istGeist ? geister : menschen[figur.jacke] }

    /// Eine von acht Richtungen, 0 schaut zum Schalter.
    static func blick(nach richtung: CGVector) -> Int {
        // Der Boden ist im Bild gestaucht, `sin 35°` rechnet die Tiefe zurück.
        let winkel = atan2(richtung.dx, -richtung.dy / 0.574) / (2 * .pi)
        return (Int((winkel * 8).rounded()) + 8) % 8
    }

    static func schritt(_ takt: Double, blick: Int) -> Int { 1 + blick * 8 + Int(takt * 8) % 8 }

    static func beiJedemLicht(_ name: String) -> [CGImage] { ["tag", "abend", "nacht"].map { lade("\(name)-\($0).jpg") } }

    /// So stark spiegelt der polierte Boden, was auf ihm steht.
    static let spiegelung: Float = 0.3

    static let hallenrahmen = CGRect(x: -420, y: -200, width: 2040, height: 1100)

    static func lade(_ datei: String) -> CGImage {
        guard let url = Bundle.main.url(forResource: datei, withExtension: nil), let quelle = CGImageSourceCreateWithURL(url as CFURL, nil),
              let bild = CGImageSourceCreateImageAtIndex(quelle, 0, nil) else { fatalError("\(datei) fehlt in der App") }
        return bild
    }
}
