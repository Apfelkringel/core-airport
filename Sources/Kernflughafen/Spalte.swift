import Flughafen
import SwiftUI

struct Spalte: View {
    static let breite = 320.0, rand = 8.0
    let leitstand: Leitstand
    @Environment(\.accessibilityReduceMotion) private var wenigerBewegung

    private struct Auswahl: Hashable {
        let gruppe: Gruppe?
        let mass: Mass
        let rueckblick: Date?
    }

    private func inhalt(_ posten: Posten, _ groesster: Double) -> Inhalt {
        let gruppe = posten.id.gruppe == leitstand.gewaehlt || posten.id.gruppe.titel == posten.id.programm.titel ? nil : posten.id.gruppe.titel
        let herkunft = [gruppe, posten.id.ort.map(Titel.von)].compactMap(\.self).joined(separator: " / ")
        let wert = switch leitstand.mass {
        case _ where leitstand.rueckblick != nil: leitstand.wert(posten).alsZahl
        case .heute: posten.heute.alsRechenzeit
        case _ where posten.exemplare == 0: wort(de: "beendet", en: "ended")
        case .speicher: posten.speicherGB.alsGB
        case .kerne: posten.kerne >= 0.05 ? posten.kerne.alsKerne : posten.wollenRechnen > 0 ? wort(de: "wartet", en: "waiting") : wort(de: "ruht", en: "idle")
        }
        return Inhalt(id: posten.id, herkunft: herkunft.isEmpty ? nil : herkunft, wert: wert, anteil: (leitstand.wert(posten) / groesster * 150).rounded() / 150,
                      bahn: leitstand.bahn(posten.id.gruppe), stehtHinten: posten.stehtHinten, hatKoffer: posten.hatKoffer, wirdErwartet: leitstand.wirdErwartet(posten.id))
    }

    private func blaettern(_ richtung: Int, _ name: String, _ zeichen: String) -> some View {
        let nachbar = leitstand.nachbar(richtung)
        return Button { leitstand.blickeZurueck(auf: nachbar) } label: {
            Label(name, systemImage: zeichen).labelStyle(.iconOnly).frame(width: 24, height: 24).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(nachbar == nil).help(name)
    }

    private func schliessen(_ name: String, _ tu: @escaping () -> Void) -> some View {
        Button(name, systemImage: "xmark.circle.fill", action: tu).labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).help(name)
    }

    var body: some View {
        @Bindable var leitstand = leitstand
        let liste = leitstand.liste
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let rueckblick = leitstand.rueckblick {
                    // Beide Pfeile stehen vor der Uhrzeit, damit sie beim Blättern unter dem Zeiger bleiben.
                    HStack(spacing: 0) {
                        blaettern(-1, wort(de: "Davor", en: "Earlier"), "chevron.left")
                        blaettern(1, wort(de: "Danach", en: "Later"), "chevron.right")
                    }
                    .padding(.leading, -7)
                    let beginn = rueckblick.beginn.alsUhrzeit, ende = rueckblick.ende.alsUhrzeit
                    Text(beginn == ende ? beginn : "\(beginn)–\(ende)").monospacedDigit()
                    schliessen(wort(de: "Zurück zu jetzt", en: "Back to now")) { leitstand.blickeZurueck(auf: nil) }
                } else if let gruppe = leitstand.gewaehlt {
                    Circle().fill(Color(nsColor: Farben.bahnen[leitstand.bahn(gruppe)])).frame(width: 10, height: 10)
                    Text(gruppe.titel).lineLimit(1)
                    schliessen(wort(de: "Alle Bahnen zeigen", en: "Show all lanes")) { leitstand.gewaehlt = nil }
                } else {
                    Text(wort(de: "Alle Bahnen", en: "All lanes"))
                }
                Spacer()
                if leitstand.gewaehlt != nil, liste.contains(where: \.istAngreifbar) {
                    let alleHinten = liste.filter(\.istAngreifbar).allSatisfy(\.stehtHinten)
                    Button(alleHinten ? wort(de: "Alle vorlassen", en: "Bring all forward") : wort(de: "Alle nach hinten", en: "Send all to back")) { leitstand.stelle(liste, hinten: !alleHinten) }
                        .font(.system(size: 13))
                        .erklaert(.platzwechsel(hinten: alleHinten, alle: true))
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .frame(height: 24)
            .padding(.horizontal, 14).padding(.top, 12)

            Picker(wort(de: "Sortieren nach", en: "Sort by"), selection: $leitstand.mass) {
                Text(wort(de: "Kerne", en: "Cores")).tag(Mass.kerne)
                Text(wort(de: "Speicher", en: "Memory")).tag(Mass.speicher)
                Text(wort(de: "Heute", en: "Today")).tag(Mass.heute)
            }
            .pickerStyle(.segmented).labelsHidden()
            .opacity(leitstand.rueckblick == nil ? 1 : 0).disabled(leitstand.rueckblick != nil).accessibilityHidden(leitstand.rueckblick != nil)
            .overlay(alignment: .trailing) {
                if leitstand.rueckblick != nil {
                    Text(wort(de: "wollten rechnen", en: "wanted a core")).font(.system(size: 12)).foregroundStyle(Color.nebensache).padding(.trailing, 2)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            ScrollViewReader { rolle in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        let groesster = max(liste.map(leitstand.wert).max() ?? 0, 0.01)
                        ForEach(liste) { posten in
                            Zeile(inhalt: inhalt(posten, groesster), istOffen: leitstand.aufgeklappt == posten.id, leitstand: leitstand).equatable()
                                // Bewegt wird die Zeile als Ganzes. Sonst blendet SwiftUI jede Zahl darin mit über.
                                .transaction { $0.animation = nil }
                                .geometryGroup()
                        }
                    }
                    .padding(.horizontal, Self.rand).padding(.bottom, 12)
                    .animation(wenigerBewegung ? nil : .smooth(duration: 0.4), value: liste.map(\.id))
                }
                // Eine andere Auswahl ist eine andere Liste. Sie beginnt oben, statt dass alle Zeilen durcheinanderlaufen.
                .id(Auswahl(gruppe: leitstand.gewaehlt, mass: leitstand.mass, rueckblick: leitstand.rueckblick?.beginn))
                .onChange(of: leitstand.aufgeklappt) { _, neu in if let neu { rolle.scrollTo(neu) } }
            }
        }
        .frame(width: Self.breite)
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .background(Color.tafel)
        .overlay(alignment: .leading) { Color.white.opacity(0.08).frame(width: 1) }
        .environment(\.colorScheme, .dark)
        .onContinuousHover { if case .active = $0 { leitstand.zeigerInListeBewegt = .now } }
    }
}

/// Alles, was eine Zeile zeigt. Bleibt es gleich, zeichnet SwiftUI sie nicht neu.
private struct Inhalt: Equatable {
    let id: Posten.ID
    let herkunft: String?
    let wert: String
    let anteil: Double
    let bahn: Int
    let stehtHinten: Bool
    let hatKoffer: Bool
    let wirdErwartet: Bool
}

private struct Zeile: View, Equatable {
    let inhalt: Inhalt
    let istOffen: Bool
    let leitstand: Leitstand

    nonisolated static func == (a: Zeile, b: Zeile) -> Bool { a.inhalt == b.inhalt && a.istOffen == b.istOffen }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { leitstand.aufgeklappt = istOffen ? nil : inhalt.id } label: {
                HStack(spacing: 10) {
                    Image(decorative: Logos.bild(inhalt.id.programm), scale: Bilder.schaerfe).resizable().frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(inhalt.id.programm.titel).font(.system(size: 13, weight: .semibold))
                            if inhalt.stehtHinten { Text(verbatim: "🐢").font(.system(size: 12)).accessibilityLabel(wort(de: "nur langsame Kerne", en: "slow cores only")).erklaert(.stehtHinten) }
                            if inhalt.hatKoffer { Text(verbatim: "🧳").font(.system(size: 12)).accessibilityLabel(wort(de: "viel Speicher", en: "lots of memory")).erklaert(.hatKoffer) }
                            if inhalt.wirdErwartet { Text(verbatim: "🔔").font(.system(size: 12)).accessibilityLabel(wort(de: "meldet sich, wenn fertig", en: "notifies when done")).erklaert(.wirdErwartet) }
                        }
                        if let herkunft = inhalt.herkunft { Text(herkunft).font(.system(size: 11)).foregroundStyle(.secondary).truncationMode(.middle) }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(inhalt.wert).font(.system(size: 13, weight: .medium)).monospacedDigit().fixedSize()
                }
                .frame(height: 30)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if istOffen { Einzelheiten(id: inhalt.id, leitstand: leitstand) }
        }
        .padding(8)
        .background(alignment: .leading) {
            let farbe = Color(nsColor: Farben.bahnen[inhalt.bahn])
            LinearGradient(colors: [farbe.opacity(0.18), farbe.opacity(0.42)], startPoint: .leading, endPoint: .trailing)
                .overlay(alignment: .trailing) { farbe.frame(width: 2) }
                .frame(width: (Spalte.breite - 2 * Spalte.rand) * inhalt.anteil)
                .opacity(inhalt.anteil > 0 ? 1 : 0)
        }
        .background(Color.white.opacity(istOffen ? 0.1 : 0.045))
        .clipShape(.rect(cornerRadius: 10))
        .onHover { leitstand.halle.hervorgehoben = $0 ? inhalt.id : nil }
    }
}

private struct Einzelheiten: View {
    let id: Posten.ID
    let leitstand: Leitstand

    var body: some View {
        let posten = leitstand.posten(id)
        HStack(spacing: 10) {
            if posten.exemplare == 0 {
                Text(wort(de: "läuft nicht mehr", en: "no longer running"))
            } else {
                Text("\(posten.exemplare) ×")
                Text(leitstand.mass == .kerne ? posten.speicherGB.alsGB : posten.kerne.alsKerne)
                if let seit = posten.seit { Text(seit.alsDauer) }
                if leitstand.mass != .heute, posten.heute >= 60 { Text(wort(de: "heute \(posten.heute.alsRechenzeit)", en: "\(posten.heute.alsRechenzeit) today")) }
            }
        }
        .font(.system(size: 11.5)).foregroundStyle(Color.nebensache).lineLimit(1).minimumScaleFactor(0.8).padding(.leading, 38)
        let ordner = posten.ordner.flatMap { $0 == "/" ? nil : $0 }
        if posten.starter != nil || ordner != nil {
            HStack(spacing: 5) {
                if let starter = posten.starter { Text(wort(de: "von \(starter.titel)", en: "from \(starter.titel)")).layoutPriority(1) }
                if posten.starter != nil, ordner != nil { Text(verbatim: "·") }
                if let ordner {
                    Button { NSWorkspace.shared.open(URL(filePath: ordner, directoryHint: .isDirectory)) } label: {
                        ViewThatFits(in: .horizontal) {
                            Text(ordner.alsKurzerPfad).underline()
                            Text((ordner as NSString).lastPathComponent).underline().truncationMode(.middle)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(wort(de: "\(ordner) im Finder öffnen", en: "Open \(ordner) in Finder"))
                }
            }
            .font(.system(size: 11.5)).foregroundStyle(Color.nebensache).lineLimit(1).padding(.leading, 38)
        }
        if posten.istAngreifbar {
            HStack {
                Button(posten.stehtHinten ? wort(de: "Vorlassen", en: "Bring forward") : wort(de: "Nach hinten", en: "Send to back")) { leitstand.stelle([posten], hinten: !posten.stehtHinten) }
                    .erklaert(.platzwechsel(hinten: posten.stehtHinten, alle: false))
                switch leitstand.abschied(posten) {
                case .keiner: Button(wort(de: "Beenden …", en: "Quit…")) { leitstand.frage = [posten] }
                case .laeuft: Text(wort(de: "wird beendet", en: "quitting")).font(.system(size: 12)).foregroundStyle(.secondary)
                case .klemmt: Button(wort(de: "Sofort beenden …", en: "Force quit…")) { leitstand.frage = [posten] }
                }
            }
            .padding(.leading, 38)
            if !id.programm.istApp {
                Toggle(wort(de: "Bescheid sagen, wenn fertig", en: "Tell me when it’s done"), isOn: Binding { leitstand.wirdErwartet(id) } set: { leitstand.erwarte(posten, $0) })
                    .toggleStyle(.checkbox).font(.system(size: 12)).padding(.leading, 38)
            }
            if posten.stehtHinten {
                Toggle(wort(de: "Auch nach einem Neustart", en: "After a restart too"), isOn: Binding { leitstand.bleibtHinten(posten) } set: { leitstand.lass(posten, dauerhaftHinten: $0) })
                    .toggleStyle(.checkbox).font(.system(size: 12)).padding(.leading, 38)
            }
        }
    }
}

private extension String {
    /// Die letzten zwei Ordner sagen, wo man ist: „…/laden/kasse“.
    var alsKurzerPfad: String {
        let pfad = (self as NSString).abbreviatingWithTildeInPath, teile = pfad.split(separator: "/")
        return teile.count > 3 ? "…/" + teile.suffix(2).joined(separator: "/") : pfad
    }
}

extension Double {
    var alsGB: String { self < 0.95 ? "\(Int((self * 1024).rounded())) MB" : "\(alsZahl) GB" }

    var alsRechenzeit: String { self < 3600 ? wort(de: "\(Int((self / 60).rounded())) Min.", en: "\(Int((self / 60).rounded())) min") : "\((self / 3600).alsZahl) \(wort(de: "Std.", en: "h"))" }
}

private extension Date {
    var alsDauer: String {
        let minuten = Int(-timeIntervalSinceNow / 60)
        return switch minuten {
        case ..<1: wort(de: "gerade gestartet", en: "just started")
        case ..<120: wort(de: "seit \(minuten) Min.", en: "for \(minuten) min")
        case ..<2880: wort(de: "seit \(minuten / 60) Std.", en: "for \(minuten / 60) h")
        default: wort(de: "seit \(minuten / 1440) Tagen", en: "for \(minuten / 1440) days")
        }
    }
}
