import AppKit
import Flughafen

@MainActor
enum Bilder {
    static let schaerfe = 4.0
    static let ansageGroesse = CGSize(width: 66, height: 30)

    static let ansagen = Dictionary(uniqueKeysWithValues: Ansage.allCases.map { ($0, sprechblase($0.text, $0.farbe, $0.schrift, breite: ansageGroesse.width)) })

    static func bild(_ groesse: CGSize, _ malen: (CGContext) -> Void) -> CGImage {
        guard let c = CGContext(data: nil, width: Int(groesse.width * schaerfe), height: Int(groesse.height * schaerfe),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { fatalError("Kein Speicher für ein Bild von \(groesse)") }
        c.translateBy(x: 0, y: groesse.height * schaerfe)
        c.scaleBy(x: schaerfe, y: -schaerfe)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        malen(c)
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage()!
    }

    static let tempoGroesse = CGSize(width: 20, height: 20)
    static let langsam = emoji("🐢"), schnell = emoji("🐇")

    private static func emoji(_ zeichen: String) -> CGImage {
        bild(tempoGroesse) { _ in (zeichen as NSString).draw(at: CGPoint(x: 1, y: 1), withAttributes: [.font: NSFont.systemFont(ofSize: 14.5)]) }
    }

    static let schildzeichenGroesse = CGSize(width: 40, height: 30)
    static let anstehende = schildzeichen("person.2.fill", 11), abflug = schildzeichen("airplane.departure", 25)

    private static func schildzeichen(_ name: String, _ punkte: Double) -> CGImage {
        bild(schildzeichenGroesse) { _ in
            let stil = NSImage.SymbolConfiguration(pointSize: punkte, weight: .semibold).applying(.init(paletteColors: [Farben.tinte]))
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(stil) else { return }
            symbol.male(in: CGRect(x: (schildzeichenGroesse.width - symbol.size.width) / 2, y: (schildzeichenGroesse.height - symbol.size.height) / 2,
                                   width: symbol.size.width, height: symbol.size.height))
        }
    }

    static func svg(_ name: String) -> NSImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg"), let svg = NSImage(contentsOf: url)
        else { fatalError("\(name).svg fehlt in der App") }
        return svg
    }

    static func namensschild(_ figur: Figur) -> CGImage {
        let gewicht = figur.speicherGB > 0 ? (figur.koffer > 0 ? "  🧳 " : "  ") + figur.speicherGB.alsGB : ""
        return sprechblase(figur.programm.titel + gewicht, Ansage.nochmal.farbe, Ansage.nochmal.schrift)
    }

    private static func sprechblase(_ text: String, _ farbe: NSColor, _ schrift: NSColor, breite fest: Double? = nil) -> CGImage {
        let text = text as NSString
        let stil: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: schrift]
        let breite = text.size(withAttributes: stil).width
        let groesse = CGSize(width: fest ?? (breite + 24).rounded(.up), height: ansageGroesse.height)
        return bild(groesse) { c in
            let mitte = groesse.width / 2
            let blase = CGMutablePath()
            blase.addRoundedRect(in: CGRect(x: mitte - breite / 2 - 7, y: 2, width: breite + 14, height: 18), cornerWidth: 9, cornerHeight: 9)
            blase.addLines(between: [CGPoint(x: mitte - 4, y: 19), CGPoint(x: mitte + 4, y: 19), CGPoint(x: mitte, y: 25)])
            c.addPath(blase)
            c.setShadow(offset: CGSize(width: 0, height: -1.2 * schaerfe), blur: 3 * schaerfe, color: CGColor(gray: 0, alpha: 0.4))
            c.setFillColor(farbe.cgColor)
            c.fillPath()
            c.setShadow(offset: .zero, blur: 0, color: nil)
            text.draw(at: CGPoint(x: mitte - breite / 2, y: 4), withAttributes: stil)
        }
    }
}

extension NSImage {
    func male(in rahmen: CGRect) {
        draw(in: rahmen, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
             hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
}

extension Ansage {
    var text: String {
        switch self {
        case .nochmal: wort(de: "nochmal", en: "again")
        case .fertig: wort(de: "fertig", en: "done")
        case .pause: wort(de: "Pause", en: "break")
        }
    }

    var farbe: NSColor {
        switch self {
        case .nochmal: .white
        case .fertig: NSColor(srgbRed: 0.17, green: 0.55, blue: 0.35, alpha: 1)
        case .pause: NSColor(srgbRed: 0.35, green: 0.39, blue: 0.45, alpha: 1)
        }
    }

    var schrift: NSColor { self == .nochmal ? Farben.tinte : .white }
}

enum Farben {
    static let gelb = hex(0xFFC92E)
    static let tinte = hex(0x23262B)

    static func hex(_ wert: UInt32) -> NSColor {
        NSColor(srgbRed: Double(wert >> 16 & 0xFF) / 255, green: Double(wert >> 8 & 0xFF) / 255, blue: Double(wert & 0xFF) / 255, alpha: 1)
    }

    /// Je Bahn von links nach rechts, passend zu den Figuren aus `Modelle/reisende.py`.
    static let bahnen = [0x9A93EE, 0x5BA3EA, 0xEE9DB9, 0x43BE93, 0xEF9F27, 0xE9706F, 0xB3B3B3].map(hex)
}
