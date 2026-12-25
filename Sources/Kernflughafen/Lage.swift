import Flughafen
import Foundation

/// Was oben links im Fenster steht. Das Dringendste zuerst.
enum Lage: Equatable {
    case haengt(String)
    case schlicht(String)
    case geister(lang: String, kurz: String, laufende: [Posten])
    case speicherKnapp(String, Gruppe)
    case amMeisten(String, Gruppe)

    static func == (a: Lage, b: Lage) -> Bool {
        switch (a, b) {
        case (.haengt(let a), .haengt(let b)), (.schlicht(let a), .schlicht(let b)): a == b
        case (.geister(let a, _, let c), .geister(let b, _, let d)): a == b && c.map(\.id) == d.map(\.id)
        case (.speicherKnapp(let a, let c), .speicherKnapp(let b, let d)), (.amMeisten(let a, let c), .amMeisten(let b, let d)): a == b && c == d
        default: false
        }
    }
}

extension Leitstand {
    var lage: Lage {
        let geister = self.geister
        if anzeige.haengt, let alter = anzeige.alter {
            return .haengt(wort(de: "Keine neuen Zahlen seit \(alter.alsSpanne)", en: "No new numbers for \(alter.alsSpanne)"))
        }
        if stand == nil { return .schlicht(wort(de: "Messung läuft", en: "Measuring")) }
        if anzeige.alter != nil {
            let uhrzeit = gemessenUm.formatted(.dateTime.hour().minute())
            return .schlicht(wort(de: "Stand von \(uhrzeit)", en: "As of \(uhrzeit)"))
        }
        if !geister.isEmpty {
            let anzahl = geister.reduce(0) { $0 + $1.exemplare }, speicher = geister.reduce(0) { $0 + $1.speicherGB }.alsGB
            let kurz = wort(de: "\(anzahl) Geisterbrowser übrig", en: "\(anzahl) ghost browser\(anzahl == 1 ? "" : "s") left over")
            return .geister(lang: "\(kurz) (\(speicher))", kurz: kurz, laufende: geister.filter { abschied($0) == .keiner })
        }
        if let gruppe = anzeige.speicherfresser {
            return .speicherKnapp(wort(de: "Speicher ist knapp: \(gruppe.titel) belegt \(anzeige.speicher)", en: "Memory is low: \(gruppe.titel) uses \(anzeige.speicher)"), gruppe)
        }
        if let gruppe = anzeige.amMeisten {
            return .amMeisten(wort(de: "Am meisten rechnet: \(gruppe.titel) (\(anzeige.kerne))", en: "Busiest: \(gruppe.titel) (\(anzeige.kerne))"), gruppe)
        }
        return .schlicht(wort(de: "Gerade ist nichts los", en: "Nothing going on"))
    }

    var wirkung: String {
        guard appsZuerst else {
            // Einzelne Programme kann man auch in der Liste nach hinten stellen.
            let hinten = hintere.count
            return hinten == 0 ? wort(de: "alle gleich dran", en: "all take equal turns") : wort(de: "🐢 \(hinten) \(hinten == 1 ? "steht" : "stehen") hinten", en: "🐢 \(hinten) sent to back")
        }
        guard let anzahl = anzeige.machenPlatz else { return wort(de: "erst bei Stau", en: "only during jams") }
        return anzahl == 0 ? wort(de: "niemand im Weg", en: "nobody in the way") : wort(de: "🐢 \(anzahl) \(anzahl == 1 ? "macht" : "machen") Platz", en: "🐢 \(anzahl) making room")
    }

    var rueckfrage: (titel: String, knopf: String, hinweis: String) {
        guard let posten = frage.first else { return ("", "", "") }
        if posten.id.gruppe == .geister, abschied(posten) == .keiner {
            return (wort(de: "Geisterbrowser beenden?", en: "Quit ghost browsers?"), wort(de: "Beenden", en: "Quit"),
                    wort(de: "Ihr Test ist wohl vorbei. Steuert sie doch noch jemand, bricht das ab.", en: "Their test looks finished. If something still drives them, it will stop."))
        }
        let wer = [posten.id.programm.titel, posten.id.ort.map(Titel.von)].compactMap(\.self).joined(separator: " in ")
        return abschied(posten) == .klemmt
            ? (wort(de: "\(wer) sofort beenden?", en: "Force quit \(wer)?"), wort(de: "Sofort beenden", en: "Force quit"),
               wort(de: "Ungesichertes geht verloren.", en: "Unsaved work will be lost."))
            : (wort(de: "\(wer) beenden?", en: "Quit \(wer)?"), wort(de: "Beenden", en: "Quit"),
               wort(de: "Was darin gerade läuft, bricht ab.", en: "Whatever it is doing right now will stop."))
    }
}
