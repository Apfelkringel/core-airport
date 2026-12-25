import Foundation
import Gtk

/// Ein Bild im Speicher, um Stücke daraus zu schneiden oder es einmal beim Start weich zu rechnen.
struct Pixel {
    let breite: Int, hoehe: Int
    private(set) var werte: [SIMD4<UInt8>]

    init(breite: Int, hoehe: Int) {
        (self.breite, self.hoehe) = (breite, hoehe)
        werte = Array(repeating: .zero, count: breite * hoehe)
    }

    init(_ textur: Textur) {
        self.init(breite: textur.breite, hoehe: textur.hoehe)
        let lader = gdk_texture_downloader_new(textur.zeiger)
        defer { gdk_texture_downloader_free(lader) }
        gdk_texture_downloader_set_format(lader, GDK_MEMORY_R8G8B8A8_PREMULTIPLIED)
        werte.withUnsafeMutableBytes { gdk_texture_downloader_download_into(lader, $0.baseAddress!.assumingMemoryBound(to: UInt8.self), gsize(breite * 4)) }
    }

    var textur: Textur {
        let daten = werte.withUnsafeBytes { g_bytes_new($0.baseAddress, gsize($0.count)) }
        defer { g_bytes_unref(daten) }
        return Textur(gdk_memory_texture_new(Int32(breite), Int32(hoehe), GDK_MEMORY_R8G8B8A8_PREMULTIPLIED, daten, gsize(breite * 4)))
    }

    func ausschnitt(x: Range<Int>, y: Range<Int>) -> Pixel {
        var teil = Pixel(breite: x.count, hoehe: y.count)
        for zeile in y { teil.werte.replaceSubrange(((zeile - y.lowerBound) * x.count)..<((zeile - y.lowerBound + 1) * x.count), with: werte[(zeile * breite + x.lowerBound)..<(zeile * breite + x.upperBound)]) }
        return teil
    }

    /// Verwischt das Bild. Was weich ist, braucht nur die halbe Auflösung.
    /// - Parameter radius: In Bildpunkten dieses Bildes.
    /// - Parameter staerke: Wie viel von einer Zeile übrig bleibt, gezählt in Bildpunkten von oben. Mehr als 1 lässt sie leuchten.
    func weich(_ radius: Double, _ staerke: (Double) -> Double) -> Pixel {
        let b = breite / 2, h = hoehe / 2, sigma = Float(radius / 2), weite = Int((sigma * 2.6).rounded(.up))
        var gewichte = (-weite...weite).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let summe = gewichte.reduce(0, +)
        gewichte = gewichte.map { $0 / summe }

        var halb = [SIMD4<Float>](repeating: .zero, count: b * h)
        for y in 0..<h {
            for x in 0..<b {
                let hier = y * 2 * breite + x * 2
                halb[y * b + x] = (SIMD4<Float>(werte[hier]) + SIMD4<Float>(werte[hier + 1]) + SIMD4<Float>(werte[hier + breite]) + SIMD4<Float>(werte[hier + breite + 1])) / 4
            }
        }
        /// Verwischt jede Zeile und legt sie als Spalte ab. Zweimal angewandt ist auch längs verwischt, und alles steht wieder richtig herum. Außerhalb des Bildes ist nichts.
        func verwischt(_ quelle: [SIMD4<Float>], breite: Int, hoehe: Int) -> [SIMD4<Float>] {
            [SIMD4<Float>](unsafeUninitializedCapacity: quelle.count) { ziel, anzahl in
                quelle.withUnsafeBufferPointer { quelle in
                    gewichte.withUnsafeBufferPointer { gewichte in
                        // Jede Zeile schreibt nur in ihre eigene Spalte.
                        nonisolated(unsafe) let (quelle, gewichte, ziel) = (quelle, gewichte, ziel)
                        DispatchQueue.concurrentPerform(iterations: hoehe) { y in
                            for x in 0..<breite {
                                var wert = SIMD4<Float>.zero
                                for versatz in max(-weite, -x)...min(weite, breite - 1 - x) { wert += quelle[y * breite + x + versatz] * gewichte[versatz + weite] }
                                ziel[x * hoehe + y] = wert
                            }
                        }
                    }
                }
                anzahl = quelle.count
            }
        }
        halb = verwischt(verwischt(halb, breite: b, hoehe: h), breite: h, hoehe: b)

        var fertig = Pixel(breite: b, hoehe: h)
        for y in 0..<h {
            let faktor = Float(staerke(Double(y * 2 + 1)))
            for x in 0..<b { fertig.werte[y * b + x] = SIMD4<UInt8>((halb[y * b + x] * faktor).clamped(lowerBound: .zero, upperBound: SIMD4(repeating: 255)) + 0.5) }
        }
        return fertig
    }
}

/// So sieht der polierte Boden, was auf ihm steht: je höher über dem Boden, desto blasser.
@MainActor
enum Spiegel {
    private static let reichweite = 62.0

    static func weich(_ bogen: Modelle.Bogen) -> Textur {
        let punkt = Double(bogen.bild.hoehe) / (bogen.zelle.height * Double(bogen.zeilen))
        return Pixel(bogen.bild).weich(1.6 * punkt) { y in
            let ueberFuss = bogen.fuss.y - (y / punkt).truncatingRemainder(dividingBy: bogen.zelle.height)
            return min(1, max(0, 1 - ueberFuss / reichweite))
        }.textur
    }

    /// Das Logo auf dem Kopf, `hoehe` Punkte über dem Boden.
    static func weich(kopf: Textur, _ groesse: CGSize, hoehe: Double) -> Textur {
        let punkt = Double(kopf.breite) / groesse.width
        return Pixel(kopf).weich(2 * punkt) { y in max(0, 1 - (groesse.height - y / punkt + hoehe) / reichweite) }.textur
    }
}
