import AVFoundation
import Flughafen
import SwiftUI

/// Die Messwerte sind ausgedacht: Echte würden zeigen, woran auf diesem Mac gearbeitet wird.
@MainActor
final class Film {
    private static let bildrate = 60
    private static let bild = CGSize(width: 1920, height: 1080)
    private static let flaeche = CGSize(width: 1820, height: 900)

    private let leitstand = Leitstand(spieltFilm: true)
    private let tafel = Klapptafel()
    private var darsteller = Darsteller()
    private var ereignisse = Ereignisse()
    private let beginn = Date.now
    private let fenster = Leinwand(contentRect: CGRect(origin: .zero, size: flaeche), styleMask: .borderless, backing: .buffered, defer: false)

    private final class Leinwand: NSWindow {
        override var backingScaleFactor: CGFloat { 2 }
    }

    /// Was zu hören sein soll, in Sekunden. Daraus macht `Film/ton.rt` die Tonspur.
    private struct Ereignisse: Encodable {
        var dauer = 0.0
        var ansagen: [Double] = []
        var klicks: [Double] = []
        var stempel: [Double] = []
        var klappen: [Double] = []
        var abflug = 0.0
        var landung = 0.0
        var abflugtafel = 0.0
    }

    private struct Einstellung {
        var mitte: CGPoint, zoom: Double
        /// Wie stark oben und unten die Ränder verschwimmen. Nur, wo dort nichts zu lesen ist.
        var randunschaerfe = 0.0

        func gemischt(mit andere: Einstellung, _ anteil: Double) -> Einstellung {
            Einstellung(mitte: CGPoint(x: mitte.x + (andere.mitte.x - mitte.x) * anteil, y: mitte.y + (andere.mitte.y - mitte.y) * anteil),
                        zoom: zoom + (andere.zoom - zoom) * anteil,
                        randunschaerfe: randunschaerfe + (andere.randunschaerfe - randunschaerfe) * anteil)
        }
    }

    private typealias Weg = [(zeit: Double, lage: Einstellung)]
    private static func punkt(_ zeit: Double, _ x: Double, _ y: Double, _ zoom: Double = 1, randunschaerfe: Double = 0) -> Weg.Element {
        (zeit, Einstellung(mitte: CGPoint(x: x, y: y), zoom: zoom, randunschaerfe: randunschaerfe))
    }

    private static let kamera = [
        punkt(0, 910, 330, 2.1, randunschaerfe: 1), punkt(3.3, 910, 330, 2.1, randunschaerfe: 1), punkt(5, 910, 450), punkt(6.2, 910, 450),
        punkt(7.6, 860, 642, 1.75), punkt(9.4, 860, 642, 1.75), punkt(13.8, 910, 450), punkt(14.6, 910, 450),
        punkt(15.8, 1300, 257, 1.75), punkt(20.8, 1300, 257, 1.75), punkt(21.8, 910, 450), punkt(22.1, 910, 450),
        punkt(23.3, 521, 258, 1.75), punkt(24.6, 521, 258, 1.75), punkt(25.8, 910, 450, 1.75), punkt(26.7, 910, 450, 1.75),
        punkt(28.3, 640, 356, 1.6, randunschaerfe: 1),
    ]

    private static let kameraDanach = [
        punkt(4.6, 640, 356, 1.6, randunschaerfe: 1), punkt(6.2, 910, 450), punkt(7.5, 910, 450), punkt(9.1, 640, 356, 1.6),
    ]

    private static let zeiger = [
        punkt(9.3, 1000, 960), punkt(13.7, 629, 859), punkt(14.4, 629, 859), punkt(15.9, 1746, 92), punkt(17.5, 1746, 92), punkt(18.6, 1757, 126), punkt(19.8, 1757, 126),
        punkt(21.7, 1780, 34), punkt(22.2, 1780, 34), punkt(23.5, 357, 34), punkt(24.7, 357, 34), punkt(25.8, 973, 492), punkt(27, 973, 492), punkt(28.6, 860, 1000),
    ]

    private enum Klick {
        static let bahn = 14.1, nachHinten = 16.9, heute = 19.1, einklappen = 21.9, geister = 24.4, bestaetigen = 26.3
        static let alle = [bahn, nachHinten, heute, einklappen, geister, bestaetigen]
    }

    @MainActor private enum Koffer {
        static let beginn = 9.7, ende = 12.7

        /// Aus der Mitte einer Schlange, dort bleibt jemand lange genug stehen.
        static func figur(_ simulation: Simulation) -> Person? {
            let schwerster = simulation.personen.max { $0.figur.speicherGB < $1.figur.speicherGB }?.figur
            let schlange = simulation.personen.filter { $0.figur.bahn == schwerster?.bahn && $0.figur.programm == schwerster?.programm }.sorted { $0.ort.y < $1.ort.y }
            return schlange.isEmpty ? nil : schlange[schlange.count / 2]
        }

        /// Wie weit Kamera und Zeiger bei der Figur sind.
        static func naehe(_ zeit: Double) -> Double { sanft((zeit - beginn + 0.4) / 1.2) * (1 - sanft((zeit - ende + 0.3) / 1.3)) }
    }
    private var gezeigter: (figur: Figur, ort: CGPoint)?

    private func ort(bei stelle: CGPoint) -> CGPoint {
        leitstand.halle.convert(leitstand.halle.ansichtspunkt(stelle), to: fenster.contentView)
    }

    private static func licht(_ zeit: Double) -> Tageslicht {
        Tageslicht(abendrot: sanft((zeit - 6.2) / 8), nacht: sanft((zeit - 26.6) / 9))
    }

    private static func sanft(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    private func spiele(_ zeit: Double, vorher: Double) {
        func ist(_ wann: Double) -> Bool { vorher < wann && wann <= zeit }
        func sage(_ text: String, um wann: Double) {
            guard ist(wann) else { return }
            tafel.sage(text, um: zeit)
            ereignisse.ansagen.append(zeit)
        }
        if ist(0) { tafel.sage("Why is your Mac slow?", um: -2) }
        sage("It has \(leitstand.simulation.schalter.count) cores.", um: 1.8)
        sage("\(leitstand.anzeige.wollenRechnen) processes want in.", um: 3.7)
        sage("Not done? Back of the line.", um: 6.4)
        sage("Big suitcase? Big memory.", um: Koffer.beginn)
        sage("Who is hogging the line?", um: 12.9)
        sage("Send them to the slow cores.", um: 15.5)
        sage("And here is the bill for today.", um: 18.5)
        sage("\(leitstand.geister.reduce(0) { $0 + $1.exemplare }) ghost browsers. Long forgotten.", um: 22.4)
        sage("Last call for all ghosts!", um: Klick.bestaetigen + 0.5)

        if ist(Koffer.beginn - 0.4) { gezeigter = Koffer.figur(leitstand.simulation).map { ($0.figur, ort(bei: $0.ort)) } }
        if ist(Koffer.beginn + 0.6) { leitstand.halle.genannt = gezeigter?.figur }
        if ist(Koffer.ende) { leitstand.halle.genannt = nil }
        if ist(Klick.bahn - 0.6) { leitstand.halle.gestreift = 1 }
        if ist(Klick.bahn) {
            leitstand.gewaehlt = leitstand.bahnen[1].gruppe
            leitstand.spalteOffen = true
        }
        if ist(Klick.bahn + 0.5) { leitstand.halle.gestreift = nil }
        if ist(Klick.nachHinten) {
            darsteller.hinten = true
            leitstand.uebernimm(darsteller.stand(), um: beginn.addingTimeInterval(zeit))
        }
        if ist(Klick.heute) { leitstand.mass = .heute }
        if ist(Klick.einklappen) {
            leitstand.spalteOffen = false
            leitstand.gewaehlt = nil
        }
        if ist(Klick.bestaetigen) {
            freigegeben = leitstand.geister.reduce(0) { $0 + $1.speicherGB }.alsGB
            leitstand.geister.forEach(leitstand.beende)
        }
        if ist(Klick.bestaetigen + 0.4) {
            darsteller.geisterLaufen = false
            leitstand.uebernimm(darsteller.stand(), um: beginn.addingTimeInterval(zeit))
        }

        guard let abflug else { return }
        sage("Goodbye, ghosts.", um: abflug + 0.4)
        sage("\(freigegeben) of memory back.", um: abflug + 3.9)
        sage("Gate 1 is free. Next, please!", um: abflug + 7.4)
        if ist(abflug + Self.tafelzeit) { zeigeAbfluege(zeit + 0.5) }
    }

    private static let tafelzeit = 12.4
    private var abflug: Double?
    private var freigegeben = ""

    private func zeigeAbfluege(_ zeit: Double) {
        func zeile(_ gate: String, _ flug: String, _ wartend: String) -> String {
            gate.padding(toLength: 5, withPad: " ", startingAt: 0) + flug.padding(toLength: 15, withPad: " ", startingAt: 0)
                + String(repeating: " ", count: 4 - wartend.count) + wartend + "  "
        }
        tafel.zeige([("Core Airport", .gelb), (String(repeating: " ", count: 14) + "Departures", .creme)], in: 0, um: zeit)
        tafel.zeige([(zeile("Gate", "Flight", "Pax") + "Status", .grau)], in: 2, um: zeit + 0.1)
        for (nummer, bahn) in leitstand.bahnen.enumerated() {
            let status: (String, Klapptafel.Farbe) = nummer == 0 ? ("Next up", .gelb) : nummer == 1 ? ("Slow lane", .gelb) : ("Boarding", .gruen)
            tafel.zeige([(zeile("\(nummer + 1)", bahn.gruppe?.titel ?? "Blender", "\(bahn.wollenRechnen)"), .creme), status], in: 3 + nummer, um: zeit + 0.2 + Double(nummer) * 0.11)
        }
        tafel.zeige([(" See what your Mac is waiting for.", .creme)], um: zeit + 1.1)
    }

    private func kameralage(_ zeit: Double) -> Einstellung {
        guard let abflug else {
            let lage = Self.lage(Self.kamera, zeit)
            guard let gezeigter else { return lage }
            return lage.gemischt(mit: Einstellung(mitte: CGPoint(x: gezeigter.ort.x, y: gezeigter.ort.y - 40), zoom: 3.4), Koffer.naehe(zeit))
        }
        if let flugzeug = leitstand.simulation.flugzeug(0), zeit < abflug + 6.5 {
            letzterFlugort = ort(bei: CGPoint(x: flugzeug.ort.x, y: flugzeug.ort.y - flugzeug.hoehe))
        }
        let zoom = 2.5, halb = Self.flaeche.width / 2 / zoom
        let mitflug = Einstellung(mitte: CGPoint(x: min(Self.flaeche.width - halb, max(halb, letzterFlugort.x + 40)), y: 247), zoom: zoom)
        return Self.lage(Self.kameraDanach, zeit - abflug).gemischt(mit: mitflug, Self.sanft((zeit - abflug - 0.2) / 1.6) * (1 - Self.sanft((zeit - abflug - 5.4) / 1.4)))
    }
    private var letzterFlugort = CGPoint.zero

    private func erfindeVorgeschichte() {
        let gruppen = leitstand.bahnen.map(\.gruppe)
        var geglaettet = gruppen.map { _ in 0.0 }
        leitstand.verlauf = Verlauf()
        for sekunden in stride(from: Verlauf.dauer, to: 26, by: -2) {
            var gezaehlt = gruppen.map { _ in 0 }
            for posten in darsteller.stand(vorMinuten: sekunden / 60).posten { gezaehlt[gruppen.firstIndex(of: posten.id.gruppe) ?? gruppen.count - 1] += posten.wollenRechnen }
            geglaettet = zip(geglaettet, gezaehlt).map { $0 + (Double($1) - $0) * 0.15 }
            leitstand.verlauf.merke(zip(gruppen, geglaettet).map { ($0, Int($1.rounded())) }, um: beginn.addingTimeInterval(-sekunden))
        }
    }

    private static func lage(_ weg: Weg, _ zeit: Double) -> Einstellung {
        guard let nach = weg.firstIndex(where: { $0.zeit > zeit }) else { return weg[weg.count - 1].lage }
        guard nach > 0 else { return weg[0].lage }
        let a = weg[nach - 1], b = weg[nach]
        return a.lage.gemischt(mit: b.lage, sanft((zeit - a.zeit) / (b.zeit - a.zeit)))
    }

    /// Mit `--probe` entstehen statt des Videos nur einzelne Bilder, je Sekunde eins. Die Ereignisse für den Ton liegen in beiden Fällen daneben.
    func drehe(nach ziel: URL) async {
        let gemerkt = leitstand.spalteOffen
        defer { leitstand.spalteOffen = gemerkt }
        NSApplication.shared.setActivationPolicy(.prohibited)
        fenster.appearance = NSAppearance(named: .aqua)
        fenster.contentView = NSHostingView(rootView: Fenster(leitstand: leitstand, aktualisierung: Aktualisierung()).frame(width: Self.flaeche.width, height: Self.flaeche.height)
            // SwiftUI bewegt nach der echten Uhr, der Film hat seine eigene.
            .transaction { $0.disablesAnimations = true })
        leitstand.spalteOffen = false

        leitstand.uebernimm(darsteller.stand(), um: beginn.addingTimeInterval(-25))
        erfindeVorgeschichte()
        for schritt in 1...1500 {
            if schritt.isMultiple(of: 120) { leitstand.uebernimm(darsteller.stand(), um: beginn.addingTimeInterval(Double(schritt) / Double(Self.bildrate) - 25)) }
            leitstand.bewege(um: 1 / Double(Self.bildrate))
        }

        await nimmRueckfrageAuf()

        let istProbe = CommandLine.arguments.contains("--probe")
        let schreiber = istProbe ? nil : Schreiber(ziel, Self.bild, Self.bildrate)
        if istProbe { try! FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true) }
        var nummer = 0
        while true {
            let zeit = Double(nummer) / Double(Self.bildrate)
            if let abflug, zeit >= abflug + Self.tafelzeit + 5 { break }
            guard zeit < 90 else { fatalError("Die Geister fliegen nicht ab") }
            leitstand.halle.tageslicht = Self.licht(zeit)
            spiele(zeit, vorher: Double(nummer - 1) / Double(Self.bildrate))
            if nummer.isMultiple(of: 120) { leitstand.uebernimm(darsteller.stand(), um: beginn.addingTimeInterval(zeit)) }
            bewege(zeit)
            if nummer.isMultiple(of: 18) { leitstand.beschrifte(um: beginn.addingTimeInterval(zeit)) }
            defer { nummer += 1 }
            if istProbe, !nummer.isMultiple(of: Self.bildrate) { continue }
            // Erst danach hat SwiftUI die Änderungen übernommen.
            try? await Task.sleep(for: .milliseconds(istProbe ? 60 : 1))
            fenster.contentView!.layoutSubtreeIfNeeded()
            CATransaction.flush()
            if let schreiber {
                await schreiber.schreibe(nummer) { male(zeit, in: $0) }
            } else {
                let c = CGContext(data: nil, width: Int(Self.bild.width), height: Int(Self.bild.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                male(zeit, in: c)
                let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
                try! png.write(to: ziel.appending(path: String(format: "%02d.png", nummer / Self.bildrate)))
            }
        }
        await schreiber?.schliesse()
        ereignisse.dauer = Double(nummer) / Double(Self.bildrate)
        ereignisse.klicks = Klick.alle
        ereignisse.klappen = tafel.klappen.filter { $0 > 0 }.sorted()
        ereignisse.abflug = abflug!
        ereignisse.abflugtafel = abflug! + Self.tafelzeit
        try! JSONEncoder().encode(ereignisse).write(to: ziel.deletingPathExtension().appendingPathExtension("json"))
    }

    private func bewege(_ zeit: Double) {
        func bedienungen() -> [Double] { leitstand.simulation.schalter.indices.map { leitstand.simulation.bedienung($0)?.anteil ?? 0 } }
        let vorher = bedienungen(), stand = leitstand.simulation.flugzeug(0)
        // Beim letzten Aufruf beeilen sich alle, sonst dauert es im Video zu lang.
        for _ in 0..<(abflug == nil && !darsteller.geisterLaufen ? 2 : 1) { leitstand.bewege(um: 1 / Double(Self.bildrate)) }
        for (a, b) in zip(vorher, bedienungen()) where a < 0.94 && b >= 0.94 { ereignisse.stempel.append(zeit) }
        let jetzt = leitstand.simulation.flugzeug(0)
        if abflug == nil, !darsteller.geisterLaufen, let jetzt, jetzt.kurs > 0 { abflug = zeit }
        if stand == nil, jetzt != nil { ereignisse.landung = zeit }
    }

    private func male(_ zeit: Double, in c: CGContext) {
        let kamera = kameralage(zeit), massstab = Self.bild.width / Self.flaeche.width * kamera.zoom
        let anstieg = Self.sanft((zeit - (abflug ?? .infinity) - Self.tafelzeit) / 0.9)
        let tafelhoehe = Klapptafel.streifen + (Self.bild.height - Klapptafel.streifen) * anstieg
        if anstieg < 1 {
            let sicht = CGAffineTransform(translationX: Self.bild.width / 2, y: (Self.bild.height + Klapptafel.streifen) / 2)
                .scaledBy(x: massstab, y: -massstab).translatedBy(x: -kamera.mitte.x, y: -kamera.mitte.y)
            c.saveGState()
            c.concatenate(sicht)
            c.interpolationQuality = .high
            maleFenster(in: c)
            c.restoreGState()
            let licht = Self.licht(zeit)
            linse.belichte(c, randunschaerfe: kamera.randunschaerfe, dunkelheit: max(licht.abendrot * 0.4, licht.nacht))
            c.saveGState()
            c.concatenate(sicht)
            maleRueckfrage(zeit, in: c)
            maleZeiger(zeit, kamera.zoom, in: c)
            c.restoreGState()
        }
        tafel.male(zeit, hoehe: tafelhoehe, in: c)
    }

    private func maleFenster(in c: CGContext) {
        let ansicht = fenster.contentView!
        c.saveGState()
        if !ansicht.layer!.contentsAreFlipped() {
            c.translateBy(x: 0, y: Self.flaeche.height)
            c.scaleBy(x: 1, y: -1)
        }
        leitstand.halle.ordneNachTiefe()
        ansicht.layer!.render(in: c)
        c.restoreGState()
    }

    private let linse = Linse()
    private var rueckfrage: (bild: CGImage, ort: CGRect)?

    /// macOS zeigt das Fenster mit der Rückfrage wirklich an. Deshalb durchsichtig und nur einmal vor dem Dreh.
    private func nimmRueckfrageAuf() async {
        fenster.alphaValue = 0
        leitstand.frage = leitstand.geister
        for _ in 0..<500 where fenster.attachedSheet == nil { try? await Task.sleep(for: .milliseconds(10)) }
        guard let blatt = fenster.attachedSheet, let ansicht = blatt.contentView else { fatalError("Die Rückfrage erscheint nicht") }
        blatt.alphaValue = 0
        try? await Task.sleep(for: .milliseconds(500))
        let schaerfe = 4, groesse = ansicht.bounds.size
        let abzug = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(groesse.width) * schaerfe, pixelsHigh: Int(groesse.height) * schaerfe, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        abzug.size = groesse
        ansicht.cacheDisplay(in: ansicht.bounds, to: abzug)
        rueckfrage = (abzug.cgImage!, CGRect(origin: CGPoint(x: (Self.flaeche.width - groesse.width) / 2, y: (Self.flaeche.height - groesse.height) / 2), size: groesse))
        leitstand.frage = []
        for _ in 0..<500 where fenster.attachedSheet != nil { try? await Task.sleep(for: .milliseconds(10)) }
        fenster.orderOut(nil)
    }

    private func maleRueckfrage(_ zeit: Double, in c: CGContext) {
        guard let (bild, ort) = rueckfrage else { return }
        let deckkraft = Self.sanft((zeit - Klick.geister) / 0.2) * (1 - Self.sanft((zeit - Klick.bestaetigen - 0.1) / 0.2))
        guard deckkraft > 0 else { return }
        c.saveGState()
        c.setAlpha(deckkraft)
        c.setFillColor(CGColor(gray: 0, alpha: 0.35))
        c.fill(CGRect(origin: .zero, size: Self.flaeche))
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -10), blur: 40, color: CGColor(gray: 0, alpha: 0.5))
        c.addPath(CGPath(roundedRect: ort, cornerWidth: 26, cornerHeight: 26, transform: nil))
        c.setFillColor(CGColor(gray: 0.97, alpha: 1))
        c.fillPath()
        c.restoreGState()
        c.translateBy(x: ort.minX, y: ort.maxY)
        c.scaleBy(x: 1, y: -1)
        c.draw(bild, in: CGRect(origin: .zero, size: ort.size))
        c.endTransparencyLayer()
        c.restoreGState()
    }

    private func maleZeiger(_ zeit: Double, _ zoom: Double, in c: CGContext) {
        let weg = Self.lage(Self.zeiger, zeit)
        let ort = gezeigter.map { weg.gemischt(mit: Einstellung(mitte: CGPoint(x: $0.ort.x + 7, y: $0.ort.y - 28), zoom: 1), Koffer.naehe(zeit)).mitte } ?? weg.mitte
        let druck = Klick.alle.map { max(0, 1 - abs(zeit - $0) / 0.12) }.max()!
        let groesse = 1.9 / sqrt(zoom) * (1 - 0.18 * druck)
        let pfeil = NSCursor.arrow
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        pfeil.image.male(in: CGRect(x: ort.x - pfeil.hotSpot.x * groesse, y: ort.y - pfeil.hotSpot.y * groesse,
                                    width: pfeil.image.size.width * groesse, height: pfeil.image.size.height * groesse))
        NSGraphicsContext.restoreGraphicsState()
    }
}

@MainActor
private final class Schreiber {
    private let datei: AVAssetWriter
    private let spur: AVAssetWriterInput
    private let bilder: AVAssetWriterInputPixelBufferAdaptor
    private let bildrate: Int

    init(_ ziel: URL, _ groesse: CGSize, _ bildrate: Int) {
        try? FileManager.default.removeItem(at: ziel)
        self.bildrate = bildrate
        datei = try! AVAssetWriter(outputURL: ziel, fileType: .mp4)
        datei.shouldOptimizeForNetworkUse = true
        spur = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: groesse.width, AVVideoHeightKey: groesse.height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 18_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        bilder = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: spur, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: groesse.width, kCVPixelBufferHeightKey as String: groesse.height,
        ])
        datei.add(spur)
        datei.startWriting()
        datei.startSession(atSourceTime: .zero)
    }

    func schreibe(_ nummer: Int, _ male: (CGContext) -> Void) async {
        while !spur.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(2)) }
        var puffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, bilder.pixelBufferPool!, &puffer)
        CVPixelBufferLockBaseAddress(puffer!, [])
        male(CGContext(data: CVPixelBufferGetBaseAddress(puffer!), width: CVPixelBufferGetWidth(puffer!), height: CVPixelBufferGetHeight(puffer!),
                       bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(puffer!), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!)
        CVPixelBufferUnlockBaseAddress(puffer!, [])
        guard bilder.append(puffer!, withPresentationTime: CMTime(value: CMTimeValue(nummer), timescale: CMTimeScale(bildrate)))
        else { fatalError("Bild \(nummer) nicht geschrieben: \(String(describing: datei.error))") }
    }

    func schliesse() async {
        spur.markAsFinished()
        await datei.finishWriting()
        guard datei.status == .completed else { fatalError("Video nicht fertig: \(String(describing: datei.error))") }
    }
}

private struct Darsteller {
    var geisterLaufen = true
    var hinten = false
    private var zufall: UInt64 = 7
    private var ausgelagert = 7.4
    private let beginn = Date.now

    private struct Rolle {
        let gruppe: Gruppe
        let pfad: String
        var befehl = ""
        var auftrag: String?
        let exemplare: Int, wollenRechnen: Int, kerne: Double, speicherGB: Double, minuten: Double, heute: Double
    }

    private static let laden = Gruppe.vorhaben("web-shop"), app = Gruppe.vorhaben("ios-app"), schnittstelle = Gruppe.vorhaben("payments-api")
    private static let rollen = [
        Rolle(gruppe: .geister, pfad: "/Applications/Google Chrome.app", exemplare: 3, wollenRechnen: 6, kerne: 1.4, speicherGB: 2.6, minuten: 312, heute: 4.6),
        Rolle(gruppe: laden, pfad: "/x/python3", befehl: "python3 -m pytest", exemplare: 8, wollenRechnen: 7, kerne: 1.4, speicherGB: 1.8, minuten: 6.5, heute: 3.4),
        Rolle(gruppe: laden, pfad: "/x/claude", auftrag: "checkout-redesign", exemplare: 2, wollenRechnen: 3, kerne: 0.6, speicherGB: 1.3, minuten: 47, heute: 2.1),
        Rolle(gruppe: laden, pfad: "/x/node", befehl: "node node_modules/vite/bin/vite.js", exemplare: 4, wollenRechnen: 5, kerne: 0.8, speicherGB: 0.9, minuten: 6, heute: 1.3),
        Rolle(gruppe: laden, pfad: "/Applications/Google Chrome.app", exemplare: 2, wollenRechnen: 4, kerne: 0.5, speicherGB: 1.2, minuten: 5, heute: 0.7),
        Rolle(gruppe: laden, pfad: "/x/postgres", exemplare: 1, wollenRechnen: 1, kerne: 0.1, speicherGB: 0.2, minuten: 6, heute: 0.2),
        Rolle(gruppe: app, pfad: "/x/swift", exemplare: 5, wollenRechnen: 7, kerne: 1.3, speicherGB: 2.1, minuten: 2.5, heute: 2.8),
        Rolle(gruppe: app, pfad: "/x/claude", auftrag: "dark-mode", exemplare: 1, wollenRechnen: 2, kerne: 0.3, speicherGB: 0.7, minuten: 31, heute: 0.8),
        Rolle(gruppe: app, pfad: "/x/git", exemplare: 1, wollenRechnen: 1, kerne: 0.1, speicherGB: 0.1, minuten: 1, heute: 0.1),
        Rolle(gruppe: schnittstelle, pfad: "/x/node", befehl: "node --test", exemplare: 6, wollenRechnen: 6, kerne: 0.8, speicherGB: 1.6, minuten: 4, heute: 1.6),
        Rolle(gruppe: schnittstelle, pfad: "/x/codex", auftrag: "retry-logic", exemplare: 1, wollenRechnen: 2, kerne: 0.3, speicherGB: 0.5, minuten: 22, heute: 0.5),
        Rolle(gruppe: .app("Google Chrome"), pfad: "/Applications/Google Chrome.app", exemplare: 1, wollenRechnen: 6, kerne: 0.7, speicherGB: 3.8, minuten: 1700, heute: 2.4),
        Rolle(gruppe: .macos, pfad: "/usr/libexec/mds", exemplare: 4, wollenRechnen: 3, kerne: 0.4, speicherGB: 0.4, minuten: 2600, heute: 1.1),
        Rolle(gruppe: .macos, pfad: "/usr/libexec/WindowServer", exemplare: 1, wollenRechnen: 1, kerne: 0.3, speicherGB: 0.7, minuten: 2600, heute: 1.9),
        Rolle(gruppe: .app("Blender"), pfad: "/Applications/Blender.app", exemplare: 1, wollenRechnen: 5, kerne: 0.6, speicherGB: 1.7, minuten: 65, heute: 0.9),
        Rolle(gruppe: .app("Visual Studio Code"), pfad: "/Applications/Visual Studio Code.app", exemplare: 1, wollenRechnen: 1, kerne: 0.13, speicherGB: 1.3, minuten: 390, heute: 0.4),
    ]

    private mutating func schwankung() -> Double {
        zufall = zufall &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(zufall >> 33) / Double(1 << 31)
    }

    mutating func stand(vorMinuten: Double = 0) -> Stand {
        var posten: [Posten] = [], heute: [Posten.ID: Double] = [:]
        for (nummer, rolle) in Self.rollen.enumerated() where (geisterLaufen || rolle.gruppe != .geister) && rolle.minuten > vorMinuten {
            let istHinten = hinten && rolle.gruppe == Self.laden
            var eintrag = Posten(Posten.ID(gruppe: rolle.gruppe, programm: Programm(pfad: rolle.pfad, befehl: rolle.befehl), ort: rolle.auftrag))
            eintrag.exemplare = rolle.exemplare
            eintrag.wollenRechnen = max(1, rolle.wollenRechnen + Int((schwankung() * 2.98).rounded(.down)) - 1)
            eintrag.kerne = rolle.kerne * (0.88 + schwankung() * 0.24) * (istHinten ? 0.6 : hinten || !geisterLaufen ? 1.2 : 1)
            eintrag.speicherGB = rolle.speicherGB
            eintrag.seit = beginn.addingTimeInterval(-rolle.minuten * 60)
            // So hohe PIDs vergibt macOS nicht, also trifft kein Eingriff einen echten Prozess.
            eintrag.eigene = [Ausweis(pid: Int32(900_000 + nummer), start: 0)]
            if istHinten { eintrag.anordnungen = [eintrag.id] }
            heute[eintrag.id] = rolle.heute * 3600
            posten.append(eintrag)
        }
        if !geisterLaufen { ausgelagert = max(4.6, ausgelagert - 0.5) }
        let auslastung = (0..<10).map { _ in min(1, 0.9 + schwankung() * 0.12) }
        return Stand(auslastung: auslastung, sparkerne: 6, posten: posten, ausgelagertGB: ausgelagert, heute: heute)
    }
}
