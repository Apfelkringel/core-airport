import Flughafen
import SwiftUI

struct Menueschild: View {
    let leitstand: Leitstand

    var body: some View {
        let wartende = leitstand.imMenueschild
        Image(systemName: "airplane.departure").accessibilityLabel(wort(de: "Kernflughafen", en: "Core Airport"))
        if wartende > ProcessInfo.processInfo.activeProcessorCount { Text(verbatim: "\(wartende)").monospacedDigit() }
    }
}

struct Menueleiste: View {
    let leitstand: Leitstand
    let meldungen: Meldungen
    @Bindable var aktualisierung: Aktualisierung
    @Environment(\.openWindow) private var oeffne

    var body: some View {
        if let neue = aktualisierung.neue {
            Button(wort(de: "Update auf \(neue.version.description) …", en: "Update to \(neue.version.description)…")) {
                zeige()
                aktualisierung.istOffen = true
            }
            Divider()
        }
        if let stand = leitstand.stand {
            Text(wort(de: "\(leitstand.anzeige.wollenRechnen) wollen auf \(stand.auslastung.count) Kerne", en: "\(leitstand.anzeige.wollenRechnen) want one of \(stand.auslastung.count) cores"))
            ForEach(leitstand.vielrechner.compactMap { bahn in bahn.gruppe.map { (gruppe: $0, kerne: bahn.verbrauch.alsKerne) } }, id: \.gruppe) { eintrag in
                Menu("\(eintrag.gruppe.titel)  \(eintrag.kerne)") { wahl(eintrag.gruppe) }
            }
            let geister = leitstand.geister.filter { leitstand.abschied($0) == .keiner }
            if !geister.isEmpty {
                Button(wort(de: "Geisterbrowser beenden …", en: "Quit Ghost Browsers…")) {
                    zeige()
                    leitstand.frage = geister
                }
            }
            let hintere = leitstand.hintere
            if leitstand.hatPlatzGemacht {
                Button(wort(de: "Wieder vorlassen", en: "Undo Make Room")) { leitstand.beendePlatz() }
            } else {
                Button(wort(de: "Platz machen", en: "Make Room")) { leitstand.machePlatz() }
            }
            if !leitstand.hatPlatzGemacht, !hintere.isEmpty { Button(wort(de: "Alle vorlassen", en: "Bring All Forward")) { leitstand.stelle(hintere, hinten: false) } }
            Divider()
        }
        Stauschalter(leitstand: leitstand, meldungen: meldungen)
        Button(wort(de: "Kernflughafen zeigen", en: "Show Core Airport")) { zeige() }
        Button(wort(de: "Beenden", en: "Quit")) { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
    }

    @ViewBuilder private func wahl(_ gruppe: Gruppe) -> some View {
        Button(wort(de: "Zeigen", en: "Show")) {
            leitstand.zeige(gruppe)
            zeige()
        }
        let angreifbare = leitstand.posten(gruppe).filter(\.istAngreifbar)
        if !angreifbare.isEmpty {
            let alleHinten = angreifbare.allSatisfy(\.stehtHinten)
            Button(alleHinten ? wort(de: "Vorlassen", en: "Bring Forward") : wort(de: "Nach hinten", en: "Send to Back")) { leitstand.stelle(angreifbare, hinten: !alleHinten) }
        }
    }

    private func zeige() {
        oeffne(id: "halle")
        NSApplication.shared.activate()
    }
}

struct Stauschalter: View {
    @Bindable var leitstand: Leitstand
    let meldungen: Meldungen

    var body: some View {
        Toggle(wort(de: "Bei Stau von selbst Platz machen", en: "Make Room Automatically During Jams"), isOn: $leitstand.machtVonSelbstPlatz)
        Toggle(wort(de: "Bei Stau melden", en: "Notify Me About Jams"), isOn: Binding { meldungen.meldetStau } set: { meldungen.schalte($0) })
    }
}
