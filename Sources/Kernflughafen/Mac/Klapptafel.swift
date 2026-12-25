import AppKit
import Flughafen

@MainActor
final class Klapptafel {
    enum Farbe: CaseIterable {
        case creme, gelb, gruen, grau

        var ton: NSColor {
            switch self {
            case .creme: Farben.hex(0xF6EFDC)
            case .gelb: Farben.gelb
            case .gruen: Farben.hex(0x6FDC9C)
            case .grau: Farben.hex(0x8E939C)
            }
        }
    }

    private struct Blatt: Hashable {
        var zeichen: Character = " "
        var farbe = Farbe.creme
    }

    private struct Zelle {
        var blaetter = [Blatt()]
        var beginn = 0.0
    }

    static let spalten = 36, zeilen = 11
    static let streifen = 132.0
    private static let zelle = CGSize(width: 46, height: 84), schritt = CGSize(width: 50, height: 94)
    private static let bild = CGSize(width: 1920, height: 1080)
    private static let fallzeit = 0.045
    private static let alphabet = Array(" ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,?!:")
    private static let grund = Farben.hex(0x0B0C0E).cgColor, kante = Farben.hex(0x3A3E46).cgColor

    private var zellen = Array(repeating: Array(repeating: Zelle(), count: spalten), count: zeilen)
    private var bilder: [Blatt: CGImage] = [:]
    private(set) var klappen: [Double] = []

    func zeige(_ stuecke: [(text: String, farbe: Farbe)], in zeile: Int = zeilen - 1, um zeit: Double) {
        let blaetter = stuecke.flatMap { stueck in stueck.text.uppercased().map { Blatt(zeichen: $0, farbe: stueck.farbe) } }
        precondition(blaetter.count <= Self.spalten, "\(stuecke.map(\.text).joined()) ist zu lang für die Tafel")
        for spalte in 0..<Self.spalten {
            let ziel = spalte < blaetter.count ? blaetter[spalte] : Blatt(), bisher = zellen[zeile][spalte].blaetter.last!
            guard ziel.zeichen != bisher.zeichen || (ziel.farbe != bisher.farbe && ziel.zeichen != " ") else { continue }
            let beginn = zeit + Double(spalte) * 0.011 + Double((spalte * 7 + zeile * 5) % 4) * 0.012
            zellen[zeile][spalte] = Zelle(blaetter: Self.weg(von: bisher, nach: ziel, hoechstens: 4 + (spalte * 5 + zeile * 3) % 5), beginn: beginn)
            klappen += (1..<zellen[zeile][spalte].blaetter.count).map { beginn + Double($0) * Self.fallzeit }
        }
    }

    func sage(_ text: String, um zeit: Double) {
        zeige([(String(repeating: " ", count: (Self.spalten - text.count) / 2) + text, .creme)], um: zeit)
    }

    private static func weg(von: Blatt, nach: Blatt, hoechstens: Int) -> [Blatt] {
        func stelle(_ blatt: Blatt) -> Int {
            guard let stelle = alphabet.firstIndex(of: blatt.zeichen) else { fatalError("„\(blatt.zeichen)“ fehlt auf der Tafel") }
            return stelle
        }
        let ende = stelle(nach), weit = (ende - stelle(von) + alphabet.count) % alphabet.count
        let zuletzt = (0..<max(1, min(weit, hoechstens))).reversed().map { Blatt(zeichen: alphabet[(ende - $0 + alphabet.count) % alphabet.count], farbe: nach.farbe) }
        return [von] + zuletzt
    }

    func male(_ zeit: Double, hoehe: Double, in c: CGContext) {
        let tafel = CGRect(x: 0, y: 0, width: Self.bild.width, height: hoehe)
        c.saveGState()
        c.clip(to: tafel)
        c.setFillColor(Self.grund)
        c.fill(tafel)
        for zeile in 0..<Self.zeilen {
            let vonUnten = Self.zeilen - 1 - zeile, unten = vonUnten == 0 ? 24 : 44 + Double(vonUnten) * Self.schritt.height
            guard unten < hoehe else { continue }
            for spalte in 0..<Self.spalten {
                let links = (Self.bild.width - Double(Self.spalten) * Self.schritt.width) / 2 + 2 + Double(spalte) * Self.schritt.width
                male(zellen[zeile][spalte], zeit, in: CGRect(origin: CGPoint(x: links, y: unten), size: Self.zelle), c)
            }
        }
        c.setFillColor(Self.kante)
        c.fill(CGRect(x: 0, y: hoehe - 3, width: tafel.width, height: 3))
        c.restoreGState()
    }

    private func male(_ zelle: Zelle, _ zeit: Double, in rahmen: CGRect, _ c: CGContext) {
        let gefallen = max(0, (zeit - zelle.beginn) / Self.fallzeit), nummer = Int(gefallen)
        guard nummer < zelle.blaetter.count - 1 else { return c.draw(bild(zelle.blaetter.last!), in: rahmen) }
        let alt = bild(zelle.blaetter[nummer]), neu = bild(zelle.blaetter[nummer + 1])
        let (unten, oben) = rahmen.divided(atDistance: rahmen.height / 2, from: .minYEdge)
        teil(neu, oben, rahmen, c)
        teil(alt, unten, rahmen, c)
        let faltung = cos((gefallen - Double(nummer)) * .pi)
        guard abs(faltung) > 0.02 else { return }
        c.saveGState()
        c.translateBy(x: 0, y: rahmen.midY)
        c.scaleBy(x: 1, y: abs(faltung))
        c.translateBy(x: 0, y: -rahmen.midY)
        let blatt = faltung > 0 ? oben : unten
        teil(faltung > 0 ? alt : neu, blatt, rahmen, c)
        c.setFillColor(CGColor(gray: faltung > 0 ? 0 : 1, alpha: 0.3 * (1 - abs(faltung))))
        c.fill(blatt)
        c.restoreGState()
    }

    private func teil(_ bild: CGImage, _ ausschnitt: CGRect, _ rahmen: CGRect, _ c: CGContext) {
        c.saveGState()
        c.clip(to: ausschnitt)
        c.draw(bild, in: rahmen)
        c.restoreGState()
    }

    private func bild(_ blatt: Blatt) -> CGImage {
        if let fertig = bilder[blatt] { return fertig }
        let ganz = CGRect(origin: .zero, size: Self.zelle)
        let neu = Bilder.bild(Self.zelle) { c in
            c.addPath(CGPath(roundedRect: ganz, cornerWidth: 5, cornerHeight: 5, transform: nil))
            c.clip()
            for (oben, von, bis) in [(0.0, 0x34373E, 0x24262B), (ganz.midY, 0x2B2D33, 0x1D1F23)] as [(CGFloat, UInt32, UInt32)] {
                let haelfte = CGRect(x: 0, y: oben, width: ganz.width, height: ganz.height / 2)
                NSGradient(starting: Farben.hex(von), ending: Farben.hex(bis))!.draw(in: haelfte, angle: 90)
            }
            let stil: [NSAttributedString.Key: Any] = [.font: NSFont(name: "HelveticaNeue-CondensedBold", size: 70)!, .foregroundColor: blatt.farbe.ton]
            let text = String(blatt.zeichen) as NSString, groesse = text.size(withAttributes: stil)
            text.draw(at: CGPoint(x: ganz.midX - groesse.width / 2, y: ganz.midY - groesse.height / 2 + 1), withAttributes: stil)
            c.setFillColor(CGColor(gray: 0, alpha: 0.75))
            c.fill(CGRect(x: 0, y: ganz.midY - 1, width: ganz.width, height: 2))
        }
        bilder[blatt] = neu
        return neu
    }
}
