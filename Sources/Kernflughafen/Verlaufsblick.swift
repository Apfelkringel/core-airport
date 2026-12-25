import Flughafen
import Foundation

/// Rechnet die Kurve im Kopf des Fensters aus: was wo liegt und was unter dem Zeiger steht.
@MainActor
struct Verlaufsblick {
    /// Wird es eng, fällt die Summe weg, nie der Name.
    typealias Beschriftung = (lang: String, kurz: String)

    let leitstand: Leitstand
    let groesse: CGSize

    private var verlauf: Verlauf { leitstand.verlauf }
    private var zeiger: CGFloat? { leitstand.zeigerAufVerlauf }
    private var breite: Double { groesse.width }
    private var ende: Date { verlauf.punkte.last?.zeit ?? .now }

    var beschriftung: Beschriftung? {
        if leitstand.zeigtTag {
            guard let abschnitt, let spitze = abschnitt.spitze else { return nil }
            return Self.text(abschnitt.beginn, Int(abschnitt.wartende.rounded()), spitze.gruppe, Int(spitze.wartende.rounded()))
        }
        guard let punkt, let spitze = punkt.bahnen.max(by: { $0.wartende < $1.wartende }), let gruppe = spitze.gruppe else { return nil }
        return Self.text(punkt.zeit, punkt.summe, gruppe, spitze.wartende)
    }

    private static func text(_ zeit: Date, _ summe: Int, _ gruppe: Gruppe, _ wartende: Int) -> Beschriftung {
        let uhrzeit = zeit.alsUhrzeit
        let lang = wort(de: "\(uhrzeit): \(summe), vor allem \(gruppe.titel) (\(wartende))", en: "\(uhrzeit): \(summe), mostly \(gruppe.titel) (\(wartende))")
        return (lang, "\(uhrzeit): \(gruppe.titel) (\(wartende))")
    }

    private func x(_ zeit: Date) -> Double { breite * (1 + zeit.timeIntervalSince(ende) / Verlauf.dauer) }

    private var punkt: Verlauf.Punkt? {
        guard let zeiger else { return nil }
        return verlauf.punkte.min { abs(x($0.zeit) - zeiger) < abs(x($1.zeit) - zeiger) }.flatMap { abs(x($0.zeit) - zeiger) < 8 ? $0 : nil }
    }

    /// Hier steht der weiße Strich unter dem Zeiger.
    var strich: Double? {
        guard let punkt else { return nil }
        return x(punkt.zeit)
    }

    /// Je Bahn eine Fläche, von unten nach oben gestapelt.
    var flaechen: [(bahn: Int, ecken: [CGPoint])] {
        let hoechste = Double(max(verlauf.punkte.map(\.summe).max() ?? 0, 10))
        var flaechen: [(bahn: Int, ecken: [CGPoint])] = []
        for abschnitt in verlauf.abschnitte where abschnitt.count > 1 {
            let stellen = abschnitt.map { x($0.zeit) }
            func linie(_ werte: [Int]) -> [CGPoint] { zip(stellen, werte).map { CGPoint(x: $0, y: groesse.height * (1 - Double($1) / hoechste * 0.94)) } }
            var unten = abschnitt.map { _ in 0 }
            for bahn in 0..<Hallenplan.bahnen {
                let oben = zip(unten, abschnitt).map { $0 + $1.bahnen[bahn].wartende }
                flaechen.append((bahn, linie(oben) + linie(unten).reversed()))
                unten = oben
            }
        }
        return flaechen
    }

    private func balken(_ abschnitt: Tagesverlauf.Abschnitt) -> ClosedRange<Double> {
        let jeSekunde = breite / Tagesverlauf.dauer, beginn = breite + abschnitt.beginn.timeIntervalSince(leitstand.gemessenUm) * jeSekunde
        // Auf halbe Punkte, sonst bleiben zwischen den Balken helle Fugen.
        func rund(_ x: Double) -> Double { (max(0, min(breite, x)) * 2).rounded() / 2 }
        return rund(beginn)...rund(beginn + Tagesverlauf.laenge * jeSekunde)
    }

    private var abschnitt: Tagesverlauf.Abschnitt? {
        guard let zeiger else { return nil }
        return leitstand.tagesverlauf.abschnitte.last { balken($0).lowerBound <= zeiger }.flatMap { balken($0).upperBound + 3 > zeiger ? $0 : nil }
    }

    /// Ein Klick zeigt in der Liste, wer es war.
    var waehlbar: Tagesverlauf.Abschnitt? { leitstand.zeigtTag ? abschnitt.flatMap { $0.kenntProgramme ? $0 : nil } : nil }

    func waehle() {
        guard let abschnitt = waehlbar else { return }
        leitstand.blickeZurueck(auf: abschnitt.beginn == leitstand.rueckblick?.beginn ? nil : abschnitt)
    }

    enum Ton { case genug, zuViel, gezeigt }

    /// Rot ist, wer keinen Kern mehr abbekommt.
    var saeulen: [(rahmen: CGRect, ton: Ton)] {
        let abschnitte = leitstand.tagesverlauf.abschnitte, kerne = Double(leitstand.stand?.auslastung.count ?? 10)
        let hoechste = max(abschnitte.map(\.wartende).max() ?? 0, 2 * kerne), jeWartendem = groesse.height * 0.94 / hoechste
        let hervorgehoben = abschnitt?.beginn ?? leitstand.rueckblick?.beginn
        return abschnitte.flatMap { abschnitt in
            let waagerecht = balken(abschnitt), istGezeigt = abschnitt.beginn == hervorgehoben
            func saeule(von unten: Double, bis oben: Double, _ ton: Ton) -> (CGRect, Ton) {
                (CGRect(x: waagerecht.lowerBound, y: groesse.height - oben * jeWartendem, width: waagerecht.upperBound - waagerecht.lowerBound, height: (oben - unten) * jeWartendem),
                 istGezeigt ? .gezeigt : ton)
            }
            return [saeule(von: 0, bis: min(abschnitt.wartende, kerne), .genug)] + (abschnitt.wartende > kerne ? [saeule(von: kerne, bis: abschnitt.wartende, .zuViel)] : [])
        }
    }
}
