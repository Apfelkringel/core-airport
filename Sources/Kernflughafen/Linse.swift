import CoreImage
import CoreImage.CIFilterBuiltins

/// Lässt den Film aussehen wie durch ein Objektiv aufgenommen: Helles leuchtet, und verschwommene Ränder machen die Halle zur Miniatur.
@MainActor
struct Linse {
    private let grafik = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .cacheIntermediates: false])

    /// Beide Stärken von 0 bis 1.
    func belichte(_ c: CGContext, randunschaerfe: Double, dunkelheit: Double) {
        guard let aufnahme = c.makeImage() else { return }
        let ganz = CGRect(x: 0, y: 0, width: aufnahme.width, height: aufnahme.height)
        guard let fertig = grafik.createCGImage(entwickelt(CIImage(cgImage: aufnahme), ganz, randunschaerfe, dunkelheit), from: ganz) else { return }
        c.saveGState()
        c.setBlendMode(.copy)
        c.draw(fertig, in: ganz)
        c.restoreGState()
    }

    private func entwickelt(_ aufnahme: CIImage, _ ganz: CGRect, _ randunschaerfe: Double, _ dunkelheit: Double) -> CIImage {
        let leuchten = CIFilter.bloom()
        leuchten.inputImage = aufnahme.clampedToExtent()
        leuchten.radius = Float(ganz.height / 60)
        leuchten.intensity = Float(0.04 + 0.08 * dunkelheit)
        guard randunschaerfe > 0 else { return leuchten.outputImage! }

        let oben = verlauf(von: ganz.height * 0.78, bis: ganz.height), unten = verlauf(von: ganz.height * 0.3, bis: 0)
        let unschaerfe = CIFilter.maskedVariableBlur()
        unschaerfe.inputImage = leuchten.outputImage
        unschaerfe.mask = oben.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: unten]).cropped(to: ganz)
        unschaerfe.radius = Float(ganz.height / 130 * randunschaerfe)
        return unschaerfe.outputImage!
    }

    private func verlauf(von: Double, bis: Double) -> CIImage {
        let verlauf = CIFilter.smoothLinearGradient()
        verlauf.point0 = CGPoint(x: 0, y: von)
        verlauf.point1 = CGPoint(x: 0, y: bis)
        verlauf.color0 = .black
        verlauf.color1 = .white
        return verlauf.outputImage!
    }
}
