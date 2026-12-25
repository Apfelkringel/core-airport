import Flughafen
import Foundation
import Gtk

@MainActor
enum Bilder {
    static let schaerfe = 4.0
    static let ansageGroesse = CGSize(width: 66, height: 30), kopfGroesse = CGSize(width: 34, height: 38)

    typealias Schild = (bild: Textur, groesse: CGSize)
    static let ansagen = Dictionary(uniqueKeysWithValues: Ansage.allCases.map { ($0, sprechblase($0.text, $0.farbe, $0.schrift, breite: ansageGroesse.width)) })

    static func namensschild(_ figur: Figur) -> Schild {
        let gewicht = figur.speicherGB > 0 ? (figur.koffer > 0 ? "  🧳 " : "  ") + figur.speicherGB.alsGB : ""
        return sprechblase(figur.programm.titel + gewicht, Ansage.nochmal.farbe, Ansage.nochmal.schrift)
    }

    private static func sprechblase(_ text: String, _ farbe: Farbe, _ schriftfarbe: Farbe, breite fest: Double? = nil) -> Schild {
        let schrift = Schrift(text, 11, .fett), masse = schrift.groesse
        let groesse = CGSize(width: fest ?? (masse.width + 24).rounded(.up), height: ansageGroesse.height), mitte = groesse.width / 2
        let bild = Aufnahmebild { leinwand in
            leinwand.mitSchatten(Farben.hex(0).deckend(0.4), versatz: 1.2, weich: 3) {
                let blase = CGRect(x: mitte - masse.width / 2 - 7, y: 2, width: masse.width + 14, height: 18)
                leinwand.ausschnitt(blase, ecken: 9) { leinwand.flaeche(blase, farbe) }
                leinwand.flaeche([CGPoint(x: mitte - 4, y: 19), CGPoint(x: mitte + 4, y: 19), CGPoint(x: mitte, y: 25)], farbe)
            }
            leinwand.zeige(schrift, bei: CGPoint(x: mitte - masse.width / 2, y: 11 - masse.height / 2), schriftfarbe)
        }
        return (bild.textur(groesse, schaerfe: schaerfe), groesse)
    }

    struct Kopf {
        let bild: Textur
        let imBoden: Textur
    }

    private static var koepfe: [[Logo]: Kopf] = [:]

    /// - Parameter hoehe: So hoch über dem Boden beginnt er.
    static func kopf(_ programm: Programm, hoehe: Double) -> Kopf {
        if let schon = koepfe[programm.logos] { return schon }
        let logo = Logos.bild(programm), vorn = CGRect(x: 0.5, y: 5, width: 33, height: 33)
        let bild = Aufnahmebild { leinwand in
            leinwand.getoent(Farben.hex(0), 0.38) {
                for stufe in stride(from: 4.5, through: 0.5, by: -0.25) { leinwand.zeige(logo, in: vorn.offsetBy(dx: 0, dy: -stufe)) }
            }
            leinwand.zeige(logo, in: vorn)
        }.textur(kopfGroesse, schaerfe: schaerfe)
        let neu = Kopf(bild: bild, imBoden: Spiegel.weich(kopf: bild, kopfGroesse, hoehe: hoehe))
        if koepfe.count >= 200 { koepfe = [:] }
        koepfe[programm.logos] = neu
        return neu
    }
}

extension Ansage {
    var farbe: Farbe {
        switch self {
        case .nochmal: Farben.weiss
        case .fertig: Farben.hex(0x2B8C59)
        case .pause: Farben.hex(0x596373)
        }
    }

    var schrift: Farbe { self == .nochmal ? Farben.tinte : Farben.weiss }
}

@MainActor
enum Logos {
    private static let groesse = 32.0, kachel = CGRect(x: 3, y: 3, width: 26, height: 26)
    private static var bilder: [[Logo]: Textur] = [:]
    private static var symbole: OpaquePointer { gtk_icon_theme_get_for_display(gdk_display_get_default()) }

    static func bild(_ programm: Programm) -> Textur {
        if let schon = bilder[programm.logos] { return schon }
        let bild = Aufnahmebild { leinwand in _ = programm.logos.first { male($0, leinwand) } }.textur(CGSize(width: groesse, height: groesse), schaerfe: Bilder.schaerfe)
        if bilder.count >= 200 { bilder = [:] }
        bilder[programm.logos] = bild
        return bild
    }

    private static func male(_ logo: Logo, _ leinwand: Leinwand) -> Bool {
        let ganz = CGRect(x: 0, y: 0, width: groesse, height: groesse)
        switch logo {
        case .app(let startdatei):
            guard let info = g_desktop_app_info_new_from_filename(startdatei) else { return false }
            defer { g_object_unref(info.roh) }
            return g_app_info_get_icon(info).map { male($0, in: ganz, leinwand) } ?? false
        case .kennung(let name):
            guard let symbol = g_themed_icon_new(name) else { return false }
            defer { g_object_unref(symbol.roh) }
            return male(symbol, in: ganz, leinwand)
        case .zeichnung(let name):
            let datei = g_file_new_for_path(Ablage.ordner + name + ".svg"), symbol = g_file_icon_new(datei)!
            defer {
                g_object_unref(symbol.roh)
                g_object_unref(datei!.roh)
            }
            male(kachel: Farben.weiss, leinwand)
            return male(symbol, in: kachel.insetBy(dx: 3, dy: 3), leinwand)
        case .symbol(let name):
            male(kachel: Farben.hex(0x3A3F47), leinwand)
            leinwand.symbol(name, in: kachel.insetBy(dx: 4.5, dy: 4.5), Farben.weiss)
        case .kuerzel(let kuerzel):
            let ton = Float(kuerzel.capitalizedAnfang.utf8.reduce(0) { ($0 * 31 + Int($1)) % 360 }) / 360
            var farbe = Farben.weiss
            gtk_hsv_to_rgb(ton, 0.55, 0.5, &farbe.red, &farbe.green, &farbe.blue)
            male(kachel: farbe, leinwand)
            let schrift = Schrift(kuerzel.capitalizedAnfang, 12, .fett), masse = schrift.groesse
            leinwand.zeige(schrift, bei: CGPoint(x: kachel.midX - masse.width / 2, y: kachel.midY - masse.height / 2), Farben.weiss)
        }
        return true
    }

    /// Fehlt das Symbol, zeigte GTK nur ein Ersatzbild. Dann lieber das Ersatzlogo.
    private static func male(_ symbol: OpaquePointer, in rahmen: CGRect, _ leinwand: Leinwand) -> Bool {
        let istBenannt = g_type_check_instance_is_a(symbol.roh.assumingMemoryBound(to: GTypeInstance.self), g_themed_icon_get_type()) != 0
        guard !istBenannt || gtk_icon_theme_has_gicon(symbole, symbol) != 0,
              let bild = gtk_icon_theme_lookup_by_gicon(symbole, symbol, Int32(rahmen.width), Int32(Bilder.schaerfe), GTK_TEXT_DIR_NONE, GtkIconLookupFlags(0)) else { return false }
        defer { g_object_unref(bild.roh) }
        leinwand.an(rahmen.origin) { gdk_paintable_snapshot(bild, leinwand.aufnahme, rahmen.width, rahmen.height) }
        return true
    }

    private static func male(kachel farbe: Farbe, _ leinwand: Leinwand) { leinwand.ausschnitt(kachel, ecken: 6) { leinwand.flaeche(kachel, farbe) } }
}

private extension String {
    var capitalizedAnfang: String { prefix(1).uppercased() + dropFirst() }
}
