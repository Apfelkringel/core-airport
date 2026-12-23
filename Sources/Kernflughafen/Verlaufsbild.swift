import Flughafen
import SwiftUI

struct Verlaufsbild: View {
    let leitstand: Leitstand
    private var verlauf: Verlauf { leitstand.verlauf }
    private var zeiger: CGFloat? { leitstand.zeigerAufVerlauf }
    private static let hoehe = 30.0

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { flaeche in
                if let text = leitstand.zeigtTag ? tagestext(flaeche.size.width) : beschriftung(flaeche.size.width) {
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
            Canvas { c, groesse in if leitstand.zeigtTag { maleTag(c, groesse) } else { male(c, groesse) } }
                .frame(height: Self.hoehe)
                .background(Color.white.opacity(0.05))
                .clipShape(.rect(cornerRadius: 6))
                .overlay {
                    GeometryReader { flaeche in
                        Color.clear.contentShape(.rect)
                            .onContinuousHover { phase in
                                if case .active(let ort) = phase { leitstand.zeigerAufVerlauf = ort.x } else { leitstand.zeigerAufVerlauf = nil }
                                (waehlbar(flaeche.size.width) == nil ? NSCursor.arrow : .pointingHand).set()
                            }
                            .onTapGesture { ort in
                                leitstand.zeigerAufVerlauf = ort.x
                                guard let abschnitt = waehlbar(flaeche.size.width) else { return }
                                leitstand.blickeZurueck(auf: abschnitt.beginn == leitstand.rueckblick?.beginn ? nil : abschnitt)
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

    private var ende: Date { verlauf.punkte.last?.zeit ?? .now }

    private func x(_ zeit: Date, _ breite: Double) -> Double { breite * (1 + zeit.timeIntervalSince(ende) / Verlauf.dauer) }

    private func punkt(_ breite: Double) -> Verlauf.Punkt? {
        guard let zeiger else { return nil }
        return verlauf.punkte.min { abs(x($0.zeit, breite) - zeiger) < abs(x($1.zeit, breite) - zeiger) }
            .flatMap { abs(x($0.zeit, breite) - zeiger) < 8 ? $0 : nil }
    }

    private func beschriftung(_ breite: Double) -> Beschriftung? {
        guard let punkt = punkt(breite), let spitze = punkt.bahnen.max(by: { $0.wartende < $1.wartende }), let gruppe = spitze.gruppe
        else { return nil }
        return Self.text(punkt.zeit, punkt.summe, gruppe, spitze.wartende)
    }

    /// Wird es eng, fällt die Summe weg, nie der Name.
    private typealias Beschriftung = (lang: String, kurz: String)

    private static func text(_ zeit: Date, _ summe: Int, _ gruppe: Gruppe, _ wartende: Int) -> Beschriftung {
        let uhrzeit = zeit.alsUhrzeit
        let lang = wort(de: "\(uhrzeit): \(summe), vor allem \(gruppe.titel) (\(wartende))", en: "\(uhrzeit): \(summe), mostly \(gruppe.titel) (\(wartende))")
        return (lang, "\(uhrzeit): \(gruppe.titel) (\(wartende))")
    }

    private func balken(_ abschnitt: Tagesverlauf.Abschnitt, _ breite: Double) -> ClosedRange<Double> {
        let jeSekunde = breite / Tagesverlauf.dauer, beginn = breite + abschnitt.beginn.timeIntervalSince(leitstand.gemessenUm) * jeSekunde
        // Auf halbe Punkte, sonst bleiben zwischen den Balken helle Fugen.
        func rund(_ x: Double) -> Double { (max(0, min(breite, x)) * 2).rounded() / 2 }
        return rund(beginn)...rund(beginn + Tagesverlauf.laenge * jeSekunde)
    }

    private func abschnitt(_ breite: Double) -> Tagesverlauf.Abschnitt? {
        guard let zeiger else { return nil }
        return leitstand.tagesverlauf.abschnitte.last { balken($0, breite).lowerBound <= zeiger }.flatMap { balken($0, breite).upperBound + 3 > zeiger ? $0 : nil }
    }

    private func waehlbar(_ breite: Double) -> Tagesverlauf.Abschnitt? {
        leitstand.zeigtTag ? abschnitt(breite).flatMap { $0.kenntProgramme ? $0 : nil } : nil
    }

    private func tagestext(_ breite: Double) -> Beschriftung? {
        guard let abschnitt = abschnitt(breite), let spitze = abschnitt.spitze else { return nil }
        return Self.text(abschnitt.beginn, Int(abschnitt.wartende.rounded()), spitze.gruppe, Int(spitze.wartende.rounded()))
    }

    /// Rot ist, wer keinen Kern mehr abbekommt.
    private func maleTag(_ c: GraphicsContext, _ groesse: CGSize) {
        let abschnitte = leitstand.tagesverlauf.abschnitte, kerne = Double(leitstand.stand?.auslastung.count ?? 10)
        let hoechste = max(abschnitte.map(\.wartende).max() ?? 0, 2 * kerne), jeWartendem = groesse.height * 0.94 / hoechste
        let hervorgehoben = abschnitt(groesse.width)?.beginn ?? leitstand.rueckblick?.beginn
        for abschnitt in abschnitte {
            let waagerecht = balken(abschnitt, groesse.width), gezeigt = abschnitt.beginn == hervorgehoben
            func saeule(von unten: Double, bis oben: Double, _ farbe: Color) {
                c.fill(Path(CGRect(x: waagerecht.lowerBound, y: groesse.height - oben * jeWartendem, width: waagerecht.upperBound - waagerecht.lowerBound, height: (oben - unten) * jeWartendem)), with: .color(gezeigt ? .white : farbe))
            }
            saeule(von: 0, bis: min(abschnitt.wartende, kerne), Color(nsColor: Farben.bahnen[1]))
            if abschnitt.wartende > kerne { saeule(von: kerne, bis: abschnitt.wartende, Color(nsColor: Farben.bahnen[5])) }
        }
    }

    private func male(_ c: GraphicsContext, _ groesse: CGSize) {
        let hoechste = Double(max(verlauf.punkte.map(\.summe).max() ?? 0, 10))
        for abschnitt in verlauf.abschnitte where abschnitt.count > 1 {
            var unten = abschnitt.map { _ in 0 }
            for bahn in 0..<Hallenplan.bahnen {
                let oben = zip(unten, abschnitt).map { $0 + $1.bahnen[bahn].wartende }
                func linie(_ werte: [Int]) -> [CGPoint] {
                    zip(abschnitt, werte).map { CGPoint(x: x($0.zeit, groesse.width), y: groesse.height * (1 - Double($1) / hoechste * 0.94)) }
                }
                var flaeche = Path()
                flaeche.addLines(linie(oben) + linie(unten).reversed())
                c.fill(flaeche, with: .color(Color(nsColor: Farben.bahnen[bahn])))
                unten = oben
            }
        }
        if let punkt = punkt(groesse.width) {
            c.fill(Path(CGRect(x: x(punkt.zeit, groesse.width) - 0.5, y: 0, width: 1, height: groesse.height)), with: .color(.white))
        }
    }
}
