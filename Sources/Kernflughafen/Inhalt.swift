import Flughafen

/// Alles, was eine Zeile zeigt. Bleibt es gleich, wird sie nicht neu gezeichnet.
struct Inhalt: Equatable, Identifiable {
    let id: Posten.ID
    let herkunft: String?
    let wert: String
    let anteil: Double
    let bahn: Int
    let stehtHinten: Bool
    let hatKoffer: Bool
    let wirdErwartet: Bool
}

extension Leitstand {
    func inhalte(_ liste: [Posten]) -> [Inhalt] {
        let groesster = max(liste.map(wert).max() ?? 0, 0.01)
        return liste.map { inhalt($0, groesster) }
    }

    private func inhalt(_ posten: Posten, _ groesster: Double) -> Inhalt {
        let gruppe = posten.id.gruppe == gewaehlt || posten.id.gruppe.titel == posten.id.programm.titel ? nil : posten.id.gruppe.titel
        let herkunft = [gruppe, posten.id.ort.map(Titel.von)].compactMap(\.self).joined(separator: " / ")
        let wert = switch mass {
        case _ where rueckblick != nil: self.wert(posten).alsZahl
        case .heute: posten.heute.alsRechenzeit
        case _ where posten.exemplare == 0: wort(de: "beendet", en: "ended")
        case .speicher: posten.speicherGB.alsGB
        case .kerne: posten.kerne >= 0.05 ? posten.kerne.alsKerne : posten.wollenRechnen > 0 ? wort(de: "wartet", en: "waiting") : wort(de: "ruht", en: "idle")
        }
        return Inhalt(id: posten.id, herkunft: herkunft.isEmpty ? nil : herkunft, wert: wert, anteil: (self.wert(posten) / groesster * 150).rounded() / 150,
                      bahn: bahn(posten.id.gruppe), stehtHinten: posten.stehtHinten, hatKoffer: posten.hatKoffer, wirdErwartet: wirdErwartet(posten.id))
    }

    /// Was in der aufgeklappten Zeile steht.
    func angaben(_ posten: Posten) -> [String] {
        guard posten.exemplare > 0 else { return [wort(de: "läuft nicht mehr", en: "no longer running")] }
        let heute = mass != .heute && posten.heute >= 60 ? wort(de: "heute \(posten.heute.alsRechenzeit)", en: "\(posten.heute.alsRechenzeit) today") : nil
        return ["\(posten.exemplare) ×", mass == .kerne ? posten.speicherGB.alsGB : posten.kerne.alsKerne, posten.seit?.alsDauer, heute].compactMap(\.self)
    }
}
