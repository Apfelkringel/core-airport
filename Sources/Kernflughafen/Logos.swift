import AppKit
import Flughafen

@MainActor
enum Logos {
    private static let groesse = 32.0
    private static var bilder: [[Logo]: CGImage] = [:]

    static func bild(_ programm: Programm) -> CGImage {
        if let schon = bilder[programm.logos] { return schon }
        let bild = Bilder.bild(CGSize(width: groesse, height: groesse)) { c in
            _ = programm.logos.first { male($0, c) }
        }
        if bilder.count >= 200 { bilder = [:] }
        bilder[programm.logos] = bild
        return bild
    }

    private static func male(_ logo: Logo, _ c: CGContext) -> Bool {
        switch logo {
        case .app(let pfad):
            return maleSymbol(pfad)
        case .kennung(let kennung):
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: kennung).map { maleSymbol($0.path) } ?? false
        case .zeichnung(let name):
            Bilder.svg(name).male(in: male(kachel: .white, c).insetBy(dx: 3, dy: 3))
        case .symbol(let name):
            let kachel = male(kachel: Farben.hex(name == "swift" ? 0xF05138 : 0x3A3F47), c)
            let stil = NSImage.SymbolConfiguration(pointSize: 17, weight: .regular).applying(.init(paletteColors: [.white]))
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(stil) else { return false }
            symbol.male(in: CGRect(x: kachel.midX - symbol.size.width / 2, y: kachel.midY - symbol.size.height / 2,
                                   width: symbol.size.width, height: symbol.size.height))
        case .kuerzel(let kuerzel):
            let text = kuerzel.prefix(1).uppercased() + kuerzel.dropFirst()
            let ton = Double(text.utf8.reduce(0) { ($0 * 31 + Int($1)) % 360 }) / 360
            let kachel = male(kachel: NSColor(hue: ton, saturation: 0.55, brightness: 0.5, alpha: 1), c)
            let schrift = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: 12, weight: .bold), .foregroundColor: NSColor.white]
            let masse = text.size(withAttributes: schrift)
            text.draw(at: CGPoint(x: kachel.midX - masse.width / 2, y: kachel.midY - masse.height / 2), withAttributes: schrift)
        }
        return true
    }

    /// Ohne eigenes Symbol liefert macOS nur ein leeres Baumuster. Dann lieber das Ersatzlogo.
    private static func maleSymbol(_ pfad: String) -> Bool {
        guard let angaben = Bundle(path: pfad)?.infoDictionary,
              angaben["CFBundleIconFile"] != nil || angaben["CFBundleIconName"] != nil else { return false }
        // Das Symbol einer Verknüpfung trägt einen Pfeil.
        let echter = URL(filePath: pfad).resolvingSymlinksInPath().path
        NSWorkspace.shared.icon(forFile: echter).male(in: CGRect(x: 0, y: 0, width: groesse, height: groesse))
        return true
    }

    private static func male(kachel farbe: NSColor, _ c: CGContext) -> CGRect {
        let rahmen = CGRect(x: 0, y: 0, width: groesse, height: groesse).insetBy(dx: 3, dy: 3)
        c.addPath(CGPath(roundedRect: rahmen, cornerWidth: 6, cornerHeight: 6, transform: nil))
        c.setFillColor(farbe.cgColor)
        c.fillPath()
        return rahmen
    }
}

extension Bilder {
    static let kopfGroesse = CGSize(width: 34, height: 38)
    private static var koepfe: [[Logo]: CGImage] = [:]
    private static var koepfeImBoden: [[Logo]: CGImage] = [:]

    static func kopfImBoden(_ programm: Programm, hoehe: Double) -> CGImage {
        if let schon = koepfeImBoden[programm.logos] { return schon }
        let bild = Spiegel.weich(kopf: kopf(programm), breite: kopfGroesse.width, hoehe: hoehe)
        koepfeImBoden[programm.logos] = bild
        return bild
    }

    static func kopf(_ programm: Programm) -> CGImage {
        if let schon = koepfe[programm.logos] { return schon }
        let logo = Logos.bild(programm)
        let vorn = CGRect(x: 0.5, y: 5, width: 33, height: 33)
        let bild = bild(kopfGroesse) { c in
            let logo = NSImage(cgImage: logo, size: .zero)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            for stufe in stride(from: 4.5, through: 0.5, by: -0.25) { logo.male(in: vorn.offsetBy(dx: 0, dy: -stufe)) }
            c.setBlendMode(.sourceAtop)
            c.setFillColor(gray: 0, alpha: 0.38)
            c.fill(CGRect(origin: .zero, size: kopfGroesse))
            c.endTransparencyLayer()
            logo.male(in: vorn)
        }
        if koepfe.count >= 200 { (koepfe, koepfeImBoden) = ([:], [:]) }
        koepfe[programm.logos] = bild
        return bild
    }
}
