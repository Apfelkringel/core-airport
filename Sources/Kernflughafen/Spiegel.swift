import CoreImage
import CoreImage.CIFilterBuiltins

/// Rechnet Bilder einmal beim Start weich. Danach kosten Spiegelung und Lichtschein nicht mehr als jedes andere Bild.
@MainActor
enum Spiegel {
    private static let grafik = CIContext(options: [.cacheIntermediates: false])

    /// Je höher ein Punkt über dem Boden liegt, desto blasser und weicher spiegelt er sich.
    static func weich(_ bogen: Modelle.Bogen) -> CGImage {
        let bild = CIImage(cgImage: bogen.bild), ganz = bild.extent
        let punkt = ganz.height / (bogen.zelle.height * Double(bogen.zeilen))
        var naehe = CIImage(color: .clear).cropped(to: ganz)
        for zeile in 0..<bogen.zeilen {
            let fuss = ganz.height - (Double(zeile) * bogen.zelle.height + bogen.fuss.y) * punkt
            let verlauf = CIFilter.linearGradient()
            verlauf.point0 = CGPoint(x: 0, y: fuss)
            verlauf.point1 = CGPoint(x: 0, y: fuss + reichweite * punkt)
            verlauf.color0 = .white
            verlauf.color1 = .clear
            let zelle = CGRect(x: 0, y: ganz.height - Double(zeile + 1) * bogen.zelle.height * punkt, width: ganz.width, height: bogen.zelle.height * punkt)
            naehe = verlauf.outputImage!.cropped(to: zelle).composited(over: naehe)
        }
        return fertig(verwischt(bild, 1.6 * punkt).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: naehe]), ganz, masstab: 0.5)
    }

    /// Das Logo auf dem Kopf, `hoehe` Punkte über dem Boden.
    static func weich(kopf: CGImage, breite: Double, hoehe: Double) -> CGImage {
        let bild = CIImage(cgImage: kopf), ganz = bild.extent, punkt = ganz.width / breite
        let verlauf = CIFilter.linearGradient()
        verlauf.point0 = CGPoint(x: 0, y: -hoehe * punkt)
        verlauf.point1 = CGPoint(x: 0, y: (reichweite - hoehe) * punkt)
        verlauf.color0 = .white
        verlauf.color1 = .clear
        return fertig(verwischt(bild, 2 * punkt).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: verlauf.outputImage!]), ganz, masstab: 0.5)
    }

    static func mitSchein(_ licht: CGImage) -> CGImage {
        let bild = CIImage(cgImage: licht)
        let hof = verwischt(bild, 5).applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 2.2, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 2.2, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 2.2, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 2.2),
        ]).applyingFilter("CIColorClamp")
        return fertig(bild.composited(over: hof), bild.extent)
    }

    private static let reichweite = 62.0

    private static func verwischt(_ bild: CIImage, _ radius: Double) -> CIImage {
        bild.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: bild.extent)
    }

    /// Was weich ist, braucht keine volle Auflösung.
    private static func fertig(_ bild: CIImage, _ ganz: CGRect, masstab: Double = 1) -> CGImage {
        let kleiner = CGAffineTransform(scaleX: masstab, y: masstab)
        guard let bild = grafik.createCGImage(bild.transformed(by: kleiner), from: ganz.applying(kleiner)) else { fatalError("Core Image rechnet nicht") }
        grafik.clearCaches()
        return bild
    }
}
