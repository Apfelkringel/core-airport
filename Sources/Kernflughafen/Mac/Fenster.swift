import Flughafen
import SwiftUI

struct Fenster: View {
    let leitstand: Leitstand
    let aktualisierung: Aktualisierung
    @Environment(\.accessibilityReduceMotion) private var wenigerBewegung

    private var istGefragt: Binding<Bool> { Binding { !leitstand.frage.isEmpty } set: { if !$0 { leitstand.frage = [] } } }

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
        .confirmationDialog(leitstand.rueckfrage.titel, isPresented: istGefragt, presenting: leitstand.frage) { gefragte in
            Button(leitstand.rueckfrage.knopf, role: .destructive) { gefragte.forEach(leitstand.beende) }
        } message: { _ in Text(leitstand.rueckfrage.hinweis) }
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
                Text(leitstand.wirkung).font(.system(size: 12)).monospacedDigit().foregroundStyle(Color.nebensache)
            }
        }
        .toggleStyle(Kippschalter())
        .fixedSize()
        .frame(width: 176, alignment: .leading)
        .erklaert(.vorrang(leitstand))
    }

    @ViewBuilder private var lage: some View {
        switch leitstand.lage {
        case .haengt(let text): Text(text).foregroundStyle(Color(red: 1, green: 0.61, blue: 0.52))
        case .schlicht(let text): Text(text)
        case .geister(let lang, let kurz, let laufende):
            HStack(spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    Text(lang)
                    Text(kurz)
                }
                .erklaert(.geisterbrowser)
                if !laufende.isEmpty {
                    Button(wort(de: "Beenden", en: "Quit")) { leitstand.frage = laufende }.font(.system(size: 13)).environment(\.colorScheme, .dark)
                }
            }
        case .speicherKnapp(let text, let gruppe):
            Button(text) {
                leitstand.mass = .speicher
                leitstand.zeige(gruppe)
            }
            .buttonStyle(.plain).foregroundStyle(Color(red: 1, green: 0.79, blue: 0.4))
        case .amMeisten(let text, let gruppe): Button(text) { leitstand.zeige(gruppe) }.buttonStyle(.plain)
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

extension Color {
    static let tafel = Color(red: 0.051, green: 0.067, blue: 0.098)
    static let nebensache = Color(red: 0.6, green: 0.65, blue: 0.74)
}
