import Flughafen
import Foundation
import Gtk

typealias Bild = Textur

/// Alles, was neben dem Programm liegt: Bilder und Logos.
enum Ablage {
    /// `bin/kernflughafen` und `share/kernflughafen` liegen immer nebeneinander, egal wo beide eingerichtet sind.
    static let ordner: String = {
        let programm = Prozessdateien.ziel("/proc/self/exe") ?? CommandLine.arguments[0]
        return ((programm as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent + "/share/kernflughafen/"
    }()
}

extension Modelle {
    private static let menschenImBoden = menschen.map(\.gespiegelt)
    static let kofferImBoden = koffer.gespiegelt
    static let schalterImBoden = schalter.map(\.gespiegelt)
    static func imBoden(_ figur: Figur) -> Bogen { menschenImBoden[figur.jacke] }

    static let flugzeuglicht = bogenWieFlugzeug(lade("flugzeug-licht.png"))
    static let flugzeugschein = bogenWieFlugzeug(Pixel(flugzeuglicht.bild).weich(5) { _ in 2.2 }.textur)
    private static func bogenWieFlugzeug(_ bild: Textur) -> Bogen { Bogen(bild: bild, zelle: flugzeuge[0].zelle, fuss: flugzeuge[0].fuss, spalten: flugzeuge[0].spalten, zeilen: flugzeuge[0].zeilen) }

    static func lade(_ datei: String) -> Textur {
        guard let textur = gdk_texture_new_from_filename(Ablage.ordner + datei, nil) else { fatalError("\(datei) fehlt in \(Ablage.ordner)") }
        return Textur(textur)
    }
}

extension Modelle.Bogen {
    /// Derselbe Bogen, wie ihn der polierte Boden zurückwirft.
    @MainActor var gespiegelt: Modelle.Bogen { Modelle.Bogen(bild: Spiegel.weich(self), zelle: zelle, fuss: fuss, spalten: spalten, zeilen: zeilen) }
}

extension Leinwand {
    func zelle(_ bogen: Modelle.Bogen, _ nummer: Int = 0, bei ort: CGPoint) {
        let rahmen = CGRect(origin: CGPoint(x: ort.x - bogen.fuss.x, y: ort.y - bogen.fuss.y), size: bogen.zelle), teil = bogen.ausschnitt(nummer)
        let ganz = CGSize(width: rahmen.width / teil.width, height: rahmen.height / teil.height)
        ausschnitt(rahmen) { zeige(bogen.bild, in: CGRect(origin: CGPoint(x: rahmen.minX - teil.minX * ganz.width, y: rahmen.minY - teil.minY * ganz.height), size: ganz)) }
    }
}

/// Dasselbe Bild bei Tag, im Abendrot und bei Nacht. Geladen ist nur, was gerade zu sehen ist.
@MainActor
final class Lichtbild {
    private struct Stufe {
        let mitte: Textur
        /// Die Ränder als eigene schmale Bilder, um sie beliebig weit nach außen zu ziehen.
        let saum: [(bild: Textur, spalte: Int, zeile: Int)]
    }

    private let namen: [String]
    private let mitSaum: Bool
    private var stufen: [Int: Stufe] = [:]

    init(_ name: String, mitSaum: Bool = false) {
        namen = ["tag", "abend", "nacht"].map { "\(name)-\($0).jpg" }
        self.mitSaum = mitSaum
    }

    private func stufe(_ nummer: Int) -> Stufe {
        if let schon = stufen[nummer] { return schon }
        let mitte = Modelle.lade(namen[nummer])
        var saum: [(Textur, Int, Int)] = []
        if mitSaum {
            let pixel = Pixel(mitte), spalten = [0..<2, 0..<pixel.breite, (pixel.breite - 2)..<pixel.breite], zeilen = [0..<2, 0..<pixel.hoehe, (pixel.hoehe - 2)..<pixel.hoehe]
            for (zeile, spalte) in [(0, 0), (0, 2), (2, 0), (2, 2), (0, 1), (2, 1), (1, 0), (1, 2)] { saum.append((pixel.ausschnitt(x: spalten[spalte], y: zeilen[zeile]).textur, spalte, zeile)) }
        }
        let neu = Stufe(mitte: mitte, saum: saum)
        stufen[nummer] = neu
        return neu
    }

    func male(_ leinwand: Leinwand, in rahmen: CGRect, _ licht: Tageslicht) {
        let deckkraft = [1, licht.abendrot, licht.nacht]
        for nummer in 0..<3 {
            guard deckkraft[nummer] > 0, !deckkraft[(nummer + 1)...].contains(1) else {
                stufen[nummer] = nil
                continue
            }
            let stufe = stufe(nummer)
            leinwand.deckend(deckkraft[nummer]) {
                // Die Stücke liegen etwas untereinander, sonst bliebe zwischen ihnen eine helle Fuge.
                let weit = 4000.0, fuge = 2.0
                let spalten = [(rahmen.minX - weit, weit + fuge), (rahmen.minX, rahmen.width), (rahmen.maxX - fuge, weit)], zeilen = [(rahmen.minY - weit, weit + fuge), (rahmen.minY, rahmen.height), (rahmen.maxY - fuge, weit)]
                for (bild, spalte, zeile) in stufe.saum { leinwand.zeige(bild, in: CGRect(x: spalten[spalte].0, y: zeilen[zeile].0, width: spalten[spalte].1, height: zeilen[zeile].1)) }
                leinwand.zeige(stufe.mitte, in: rahmen)
            }
        }
    }
}
