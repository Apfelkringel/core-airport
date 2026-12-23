import Flughafen
import SwiftUI

struct Fenster: View {
    let leitstand: Leitstand
    let aktualisierung: Aktualisierung
    @Environment(\.accessibilityReduceMotion) private var wenigerBewegung

    private var istGefragt: Binding<Bool> { Binding { !leitstand.frage.isEmpty } set: { if !$0 { leitstand.frage = [] } } }

    private var frage: (titel: String, knopf: String, hinweis: String) {
        guard let posten = leitstand.frage.first else { return ("", "", "") }
        if posten.id.gruppe == .geister, leitstand.abschied(posten) == .keiner {
            return (wort(de: "Geisterbrowser beenden?", en: "Quit ghost browsers?"), wort(de: "Beenden", en: "Quit"),
                    wort(de: "Ihr Test ist wohl vorbei. Steuert sie doch noch jemand, bricht das ab.", en: "Their test looks finished. If something still drives them, it will stop."))
        }
        let wer = [posten.id.programm.titel, posten.id.ort.map(Titel.von)].compactMap(\.self).joined(separator: " in ")
        return leitstand.abschied(posten) == .klemmt
            ? (wort(de: "\(wer) sofort beenden?", en: "Force quit \(wer)?"), wort(de: "Sofort beenden", en: "Force quit"),
               wort(de: "Ungesichertes geht verloren.", en: "Unsaved work will be lost."))
            : (wort(de: "\(wer) beenden?", en: "Quit \(wer)?"), wort(de: "Beenden", en: "Quit"),
               wort(de: "Was darin gerade läuft, bricht ab.", en: "Whatever it is doing right now will stop."))
    }

    var body: some View {
        VStack(spacing: 0) {
            Tafel(leitstand: leitstand, aktualisierung: aktualisierung)
            HStack(spacing: 0) {
                Halle(leitstand: leitstand)
                if leitstand.spalteOffen { Spalte(leitstand: leitstand).transition(.move(edge: .trailing)) }
            }
            .animation(wenigerBewegung ? nil : .smooth(duration: 0.3), value: leitstand.spalteOffen)
            .clipped()
            .opacity(leitstand.istLive ? 1 : 0.4)
        }
        .zeigtKarten(leitstand.karten)
        .frame(minWidth: 1100, minHeight: 720)
        .confirmationDialog(frage.titel, isPresented: istGefragt, presenting: leitstand.frage) { gefragte in
            Button(frage.knopf, role: .destructive) { gefragte.forEach(leitstand.beende) }
        } message: { _ in Text(frage.hinweis) }
    }
}

private struct Tafel: View {
    @Bindable var leitstand: Leitstand
    let aktualisierung: Aktualisierung
    private var anzeige: Leitstand.Anzeige { leitstand.anzeige }
    private var stand: Stand? { leitstand.stand }

    var body: some View {
        HStack(spacing: 24) {
            lage.font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.white)
                .layoutPriority(2)
            Spacer(minLength: 0)
            if let stand {
                vorrang
                ViewThatFits(in: .horizontal) {
                    Verlaufsbild(leitstand: leitstand).frame(width: 250)
                    Verlaufsbild(leitstand: leitstand).frame(width: 150)
                    Color.clear.frame(width: 0, height: 0)
                }
                .layoutPriority(1)
                wert(wort(de: "wollen rechnen", en: "want a core"), "\(anzeige.wollenRechnen)")
                    .erklaert(.wollenRechnen(anzeige.wollenRechnen, kerne: stand.auslastung.count))
                wert(wort(de: "Kerne beschäftigt", en: "cores busy"), "\(stand.auslastung.reduce(0, +).alsZahl)" + wort(de: " von ", en: " of ") + "\(stand.auslastung.count)",
                     platzFuer: "8,8" + wort(de: " von ", en: " of ") + "\(stand.auslastung.count)")
                    .erklaert(.beschaeftigt(stand.auslastung.reduce(0, +).alsZahl, kerne: stand.auslastung.count, langsame: leitstand.simulation.schalter.count(where: \.istLangsam)))
                wert(wort(de: "auf Platte ausgelagert", en: "swapped to disk"), "\(stand.ausgelagertGB.alsZahl) GB")
                    .erklaert(.ausgelagert(stand.ausgelagertGB))
            }
            Updateknopf(aktualisierung: aktualisierung)
            let umklappen = leitstand.spalteOffen ? wort(de: "Liste einklappen", en: "Hide list") : wort(de: "Liste ausklappen", en: "Show list")
            Button(umklappen, systemImage: "sidebar.right") { leitstand.spalteOffen.toggle() }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 17)).foregroundStyle(Color.nebensache)
                .help(umklappen)
                .keyboardShortcut("l")
        }
        .padding(.horizontal, 28)
        .frame(height: 66)
        .background(LinearGradient(colors: [Color(red: 0.086, green: 0.11, blue: 0.157), .tafel], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .bottom) { Color.white.opacity(0.08).frame(height: 1) }
    }

    /// Der Schalter sagt, was gilt. Die Zeile darunter, was er gerade bewirkt.
    private var vorrang: some View {
        Toggle(isOn: $leitstand.appsZuerst) {
            VStack(alignment: .leading, spacing: 2) {
                Text(wort(de: "Meine Apps zuerst", en: "My apps first")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(wirkung).font(.system(size: 12)).monospacedDigit().foregroundStyle(Color.nebensache)
            }
        }
        .toggleStyle(Kippschalter())
        .fixedSize()
        .frame(width: 176, alignment: .leading)
        .erklaert(.vorrang(leitstand))
    }

    private var wirkung: String {
        guard leitstand.appsZuerst else {
            // Einzelne Programme kann man auch in der Liste nach hinten stellen.
            let hinten = leitstand.hintere.count
            return hinten == 0 ? wort(de: "alle gleich dran", en: "all take equal turns") : wort(de: "🐢 \(hinten) \(hinten == 1 ? "steht" : "stehen") hinten", en: "🐢 \(hinten) sent to back")
        }
        guard let anzahl = anzeige.machenPlatz else { return wort(de: "erst bei Stau", en: "only during jams") }
        return anzahl == 0 ? wort(de: "niemand im Weg", en: "nobody in the way") : wort(de: "🐢 \(anzahl) \(anzahl == 1 ? "macht" : "machen") Platz", en: "🐢 \(anzahl) making room")
    }

    @ViewBuilder private var lage: some View {
        let geister = leitstand.geister
        if anzeige.haengt, let alter = anzeige.alter {
            Text(wort(de: "Keine neuen Zahlen seit \(alter.alsSpanne)", en: "No new numbers for \(alter.alsSpanne)"))
                .foregroundStyle(Color(red: 1, green: 0.61, blue: 0.52))
        } else if stand == nil {
            Text(wort(de: "Messung läuft", en: "Measuring"))
        } else if anzeige.alter != nil {
            let uhrzeit = leitstand.gemessenUm.formatted(.dateTime.hour().minute())
            Text(wort(de: "Stand von \(uhrzeit)", en: "As of \(uhrzeit)"))
        } else if !geister.isEmpty {
            HStack(spacing: 14) {
                let anzahl = geister.reduce(0) { $0 + $1.exemplare }, speicher = geister.reduce(0) { $0 + $1.speicherGB }.alsGB
                let kurz = wort(de: "\(anzahl) Geisterbrowser übrig", en: "\(anzahl) ghost browser\(anzahl == 1 ? "" : "s") left over")
                ViewThatFits(in: .horizontal) {
                    Text("\(kurz) (\(speicher))")
                    Text(kurz)
                }
                .erklaert(.geisterbrowser)
                let laufende = geister.filter { leitstand.abschied($0) == .keiner }
                if !laufende.isEmpty {
                    Button(wort(de: "Beenden", en: "Quit")) { leitstand.frage = laufende }.font(.system(size: 13)).environment(\.colorScheme, .dark)
                }
            }
        } else if let gruppe = anzeige.speicherfresser {
            Button(wort(de: "Speicher ist knapp: \(gruppe.titel) belegt \(anzeige.speicher)", en: "Memory is low: \(gruppe.titel) uses \(anzeige.speicher)")) {
                leitstand.mass = .speicher
                leitstand.zeige(gruppe)
            }
            .buttonStyle(.plain).foregroundStyle(Color(red: 1, green: 0.79, blue: 0.4))
        } else if let gruppe = anzeige.amMeisten {
            Button(wort(de: "Am meisten rechnet: \(gruppe.titel) (\(anzeige.kerne))", en: "Busiest: \(gruppe.titel) (\(anzeige.kerne))")) {
                leitstand.zeige(gruppe)
            }
            .buttonStyle(.plain)
        } else {
            Text(wort(de: "Gerade ist nichts los", en: "Nothing going on"))
        }
    }

    /// - Parameter platzFuer: Der breiteste mögliche Wert. Sonst rückt mit jeder Messung alles links davon.
    private func wert(_ name: String, _ wert: String, platzFuer breitester: String = "") -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.system(size: 12)).foregroundStyle(Color.nebensache)
            ZStack(alignment: .leading) {
                Text(breitester).hidden()
                Text(wert)
            }
            .font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Der Schalter von macOS verliert im Hintergrund seine Farbe. Gerade dort soll man aber sehen, ob er an ist.
private struct Kippschalter: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var wenigerBewegung

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                Capsule().fill(configuration.isOn ? Color(nsColor: .systemGreen) : Color.white.opacity(0.22)).frame(width: 34, height: 20)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(.white).padding(2) }
                    .animation(wenigerBewegung ? nil : .smooth(duration: 0.2), value: configuration.isOn)
                configuration.label
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

private struct Halle: View {
    let leitstand: Leitstand

    var body: some View {
        Einbettung(ansicht: leitstand.halle)
            .onContinuousHover { phase in
                if case .active(let ort) = phase { leitstand.zeige(auf: ort) } else { leitstand.zeige(auf: nil) }
            }
            .onTapGesture { leitstand.waehle(bei: $0) }
            .karte(gegenstand.flatMap { .gegenstand($0, leitstand) }, an: gegenstand.flatMap(leitstand.halle.rahmen))
            .accessibilityElement()
            .accessibilityLabel(wort(de: "Warteschlangen vor den Kernen", en: "Queues in front of the CPU cores"))
            .accessibilityValue(alsText)
    }

    private var gegenstand: HallenAnsicht.Gegenstand? { leitstand.karten.offen as? HallenAnsicht.Gegenstand }

    private var alsText: String {
        leitstand.bahnen.compactMap { bahn in bahn.gruppe.map { "\($0.titel): \(bahn.wollenRechnen)" } }.joined(separator: ", ")
    }

    private struct Einbettung: NSViewRepresentable {
        let ansicht: HallenAnsicht
        func makeNSView(context: Context) -> HallenAnsicht { ansicht }
        func updateNSView(_: HallenAnsicht, context: Context) {}
    }
}

private extension Int {
    var alsSpanne: String {
        switch self {
        case ..<120: wort(de: "\(self) Sekunden", en: "\(self) seconds")
        case ..<7200: wort(de: "\(self / 60) Minuten", en: "\(self / 60) minutes")
        default: wort(de: "\(self / 3600) Stunden", en: "\(self / 3600) hours")
        }
    }
}

extension Color {
    static let tafel = Color(red: 0.051, green: 0.067, blue: 0.098)
    static let nebensache = Color(red: 0.6, green: 0.65, blue: 0.74)
}
