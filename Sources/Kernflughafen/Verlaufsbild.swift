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
                Text(beschriftung(flaeche.size.width)).font(.system(size: 12)).foregroundStyle(Color.nebensache).lineLimit(1)
            }
            .frame(height: 15)
            Canvas { c, groesse in male(c, groesse) }
                .frame(height: Self.hoehe)
                .background(Color.white.opacity(0.05))
                .clipShape(.rect(cornerRadius: 6))
                .onContinuousHover { phase in
                    if case .active(let ort) = phase { leitstand.zeigerAufVerlauf = ort.x } else { leitstand.zeigerAufVerlauf = nil }
                }
        }
        .accessibilityHidden(true)
    }

    private var ende: Date { verlauf.punkte.last?.zeit ?? .now }

    private func x(_ zeit: Date, _ breite: Double) -> Double { breite * (1 + zeit.timeIntervalSince(ende) / Verlauf.dauer) }

    private func punkt(_ breite: Double) -> Verlauf.Punkt? {
        guard let zeiger else { return nil }
        return verlauf.punkte.min { abs(x($0.zeit, breite) - zeiger) < abs(x($1.zeit, breite) - zeiger) }
            .flatMap { abs(x($0.zeit, breite) - zeiger) < 8 ? $0 : nil }
    }

    private func beschriftung(_ breite: Double) -> String {
        guard let punkt = punkt(breite), let spitze = punkt.bahnen.max(by: { $0.wartende < $1.wartende }), let gruppe = spitze.gruppe
        else { return wort(de: "letzte 10 Minuten", en: "last 10 minutes") }
        let uhrzeit = punkt.zeit.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: .anzeige))
        return wort(de: "\(uhrzeit): \(punkt.summe), vor allem \(gruppe.titel) (\(spitze.wartende))", en: "\(uhrzeit): \(punkt.summe), mostly \(gruppe.titel) (\(spitze.wartende))")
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
