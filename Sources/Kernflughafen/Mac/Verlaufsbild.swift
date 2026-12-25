import Flughafen
import SwiftUI

struct Verlaufsbild: View {
    let leitstand: Leitstand
    private static let hoehe = 30.0

    private func blick(_ breite: Double) -> Verlaufsblick { Verlaufsblick(leitstand: leitstand, groesse: CGSize(width: breite, height: Self.hoehe)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { flaeche in
                if let text = blick(flaeche.size.width).beschriftung {
                    ViewThatFits(in: .horizontal) {
                        Text(text.lang)
                        Text(text.kurz)
                    }
                    .foregroundStyle(Color.nebensache)
                } else {
                    HStack(spacing: 12) {
                        reiter(wort(de: "10 Minuten", en: "10 minutes"), tag: false)
                        reiter(wort(de: "24 Stunden", en: "24 hours"), tag: true)
                    }
                }
            }
            .font(.system(size: 12)).lineLimit(1)
            .frame(height: 15)
            Canvas { c, groesse in male(c, groesse) }
                .frame(height: Self.hoehe)
                .background(Color.white.opacity(0.05))
                .clipShape(.rect(cornerRadius: 6))
                .overlay {
                    GeometryReader { flaeche in
                        Color.clear.contentShape(.rect)
                            .onContinuousHover { phase in
                                if case .active(let ort) = phase { leitstand.zeigerAufVerlauf = ort.x } else { leitstand.zeigerAufVerlauf = nil }
                                (blick(flaeche.size.width).waehlbar == nil ? NSCursor.arrow : .pointingHand).set()
                            }
                            .onTapGesture { ort in
                                leitstand.zeigerAufVerlauf = ort.x
                                blick(flaeche.size.width).waehle()
                            }
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(wort(de: "Wer zuletzt anstand", en: "Who queued recently"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { leitstand.blickeZurueck(auf: leitstand.tagesverlauf.abschnitte.last(where: \.kenntProgramme)) }
                .accessibilityHidden(!leitstand.zeigtTag)
        }
    }

    private func reiter(_ name: String, tag: Bool) -> some View {
        let istAn = leitstand.zeigtTag == tag
        return Button(name) { leitstand.zeigtTag = tag }
            .buttonStyle(.plain).fixedSize()
            .foregroundStyle(istAn ? .white : Color.nebensache)
            // Unter der Kurve, sonst verdeckte die Karte, was sie erklärt.
            .erklaert(.verlauf(tag: tag), an: CGRect(x: 0, y: 0, width: 60, height: 20 + Self.hoehe))
            .accessibilityAddTraits(istAn ? .isSelected : [])
    }

    private func male(_ c: GraphicsContext, _ groesse: CGSize) {
        let blick = blick(groesse.width)
        if leitstand.zeigtTag {
            for (rahmen, ton) in blick.saeulen {
                let farbe = switch ton {
                case .genug: Color(nsColor: Farben.bahnen[1])
                case .zuViel: Color(nsColor: Farben.bahnen[5])
                case .gezeigt: Color.white
                }
                c.fill(Path(rahmen), with: .color(farbe))
            }
        } else {
            for (bahn, ecken) in blick.flaechen {
                var flaeche = Path()
                flaeche.addLines(ecken)
                c.fill(flaeche, with: .color(Color(nsColor: Farben.bahnen[bahn])))
            }
            if let x = blick.strich { c.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: groesse.height)), with: .color(.white)) }
        }
    }
}
