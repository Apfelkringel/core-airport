import AppKit
import Flughafen

typealias Bild = CGImage

extension Modelle {
    static let flugzeuglichter = Spiegel.mitSchein(lade("flugzeug-licht.png"))
    private static let menschenImBoden = menschen.map(\.gespiegelt)
    static let kofferImBoden = koffer.gespiegelt
    static let schalterImBoden = schalter.map(\.gespiegelt)
    static func imBoden(_ figur: Figur) -> Bogen { menschenImBoden[figur.jacke] }

    static func beiJedemLicht(_ name: String) -> [Bild] { ["tag", "abend", "nacht"].map { lade("\(name)-\($0).jpg") } }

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

    static func lade(_ datei: String) -> CGImage {
        guard let url = Bundle.main.url(forResource: datei, withExtension: nil), let quelle = CGImageSourceCreateWithURL(url as CFURL, nil),
              let bild = CGImageSourceCreateImageAtIndex(quelle, 0, nil) else { fatalError("\(datei) fehlt in der App") }
        return bild
    }
}

extension Modelle.Bogen {
    /// Derselbe Bogen, wie ihn der polierte Boden zurückwirft.
    @MainActor var gespiegelt: Modelle.Bogen { Modelle.Bogen(bild: Spiegel.weich(self), zelle: zelle, fuss: fuss, spalten: spalten, zeilen: zeilen) }

    @MainActor func zeige(_ nummer: Int, auf ebene: CALayer, bei ort: CGPoint) {
        ebene.anchorPoint = CGPoint(x: fuss.x / zelle.width, y: fuss.y / zelle.height)
        ebene.bounds.size = zelle
        ebene.position = ort
        ebene.contents = bild
        ebene.contentsRect = ausschnitt(nummer)
        ebene.minificationFilter = .trilinear
    }
}
