import Flughafen
import SwiftUI

/// Was eine Karte beim Drüberfahren sagt. Zahlen darin sind die von eben, nicht nur Beispiele.
struct Erklaerung: Equatable {
    let titel: String
    let text: String
    var nebenbei: String?
    var liegtDarueber = false
}

@MainActor
extension Erklaerung {
    static func vorrang(_ leitstand: Leitstand) -> Erklaerung {
        let titel = wort(de: "Meine Apps zuerst", en: "My apps first")
        let pause = wort(de: "Bist du 5 Minuten weg, dürfen alle wieder überall rechnen.", en: "When you are away for 5 minutes, everything may use all cores again.")
        guard leitstand.appsZuerst else {
            let hinten = leitstand.hintere.count
            return Erklaerung(titel: titel, text: wort(de: "Für Momente, in denen der Mac hakt: Deine Apps rechnen dann auf den schnellen Kernen 🐇, Skripte und Testbrowser auf den langsamen 🐢. Beendet wird nichts.",
                                                       en: "For when your Mac stutters: your apps get the fast cores 🐇, scripts and test browsers the slow ones 🐢. Nothing is quit."),
                              nebenbei: hinten == 0 ? nil : wort(de: "\(hinten) \(hinten == 1 ? "Programm hast" : "Programme hast") du in der Liste selbst nach hinten gestellt.", en: "You sent \(hinten) program\(hinten == 1 ? "" : "s") to the back in the list."))
        }
        guard let anzahl = leitstand.anzeige.machenPlatz else {
            return Erklaerung(titel: titel, text: wort(de: "Springt an, wenn der Mac voll ist und du davor sitzt. Dann bekommen deine Apps die schnellen Kerne 🐇, Skripte und Testbrowser die langsamen 🐢. Beendet wird nichts.",
                                                       en: "Kicks in when your Mac is full and you are using it. Then your apps get the fast cores 🐇, scripts and test browsers the slow ones 🐢. Nothing is quit."), nebenbei: nil)
        }
        guard anzahl > 0 else {
            return Erklaerung(titel: titel, text: wort(de: "Der Mac ist voll, aber im Hintergrund rechnet nichts, das Platz machen könnte.", en: "Your Mac is full, but nothing in the background could make room."), nebenbei: pause)
        }
        let namen = leitstand.platzMachende.formatted(.list(type: .and, width: .narrow).locale(.anzeige))
        return Erklaerung(titel: titel, text: wort(de: "Der Mac ist voll. Deine Apps haben die schnellen Kerne 🐇, \(anzahl) \(anzahl == 1 ? "Programm" : "Programme") im Hintergrund \(anzahl == 1 ? "rechnet" : "rechnen") solange auf den langsamen 🐢. Beendet wird nichts.",
                                                   en: "Your Mac is full. Your apps get the fast cores 🐇, \(anzahl) background program\(anzahl == 1 ? " uses" : "s use") the slow ones 🐢 for now. Nothing is quit."),
                          nebenbei: wort(de: "Gerade langsamer: \(namen)", en: "Slower right now: \(namen)"))
    }

    static func wollenRechnen(_ anzahl: Int, kerne: Int) -> Erklaerung {
        Erklaerung(titel: wort(de: "\(anzahl) \(anzahl == 1 ? "will" : "wollen") rechnen", en: "\(anzahl) want\(anzahl == 1 ? "s" : "") a core"),
                   text: anzahl > kerne
                       ? wort(de: "Mehr als \(kerne) zugleich schafft dein Mac nicht, so viele Kerne hat er. Die anderen \(anzahl - kerne) stehen an.", en: "Your Mac has \(kerne) cores, so only \(kerne) can run at once. The other \(anzahl - kerne) are in line.")
                       : wort(de: "Dein Mac hat \(kerne) Kerne. Da kommt jeder gleich dran.", en: "Your Mac has \(kerne) cores, so nobody has to wait."),
                   nebenbei: wort(de: "Die Zahlen sind gemessen. Wer wann an welchem Schalter steht, ist nachgestellt.", en: "The numbers are measured. Who stands at which desk when is re-enacted."))
    }

    static func beschaeftigt(_ zahl: String, kerne: Int, langsame: Int) -> Erklaerung {
        let sorten = langsame == 0 ? "" : wort(de: " \(langsame) sind langsam 🐢 und sparen Strom, \(kerne - langsame) sind schnell 🐇.", en: " \(langsame) are slow 🐢 and save power, \(kerne - langsame) are fast 🐇.")
        return Erklaerung(titel: wort(de: "\(zahl) von \(kerne) Kernen beschäftigt", en: "\(zahl) of \(kerne) cores busy"),
                          text: wort(de: "Ein Kern rechnet immer nur für einen. Sind alle beschäftigt, wachsen die Schlangen.", en: "A core serves one at a time. When all are busy, the lines grow.") + sorten)
    }

    static func ausgelagert(_ gigabyte: Double) -> Erklaerung {
        Erklaerung(titel: wort(de: "\(gigabyte.alsZahl) GB auf Platte ausgelagert", en: "\(gigabyte.alsZahl) GB swapped to disk"),
                   text: gigabyte < 0.05
                       ? wort(de: "Alles passt in den Arbeitsspeicher.", en: "Everything fits in memory.")
                       : wort(de: "Der Arbeitsspeicher hat nicht für alles gereicht. Was lange niemand gebraucht hat, liegt jetzt auf der Platte. Es zurückzuholen dauert.", en: "Memory was not enough for everything. What nobody used for a while now sits on disk. Getting it back takes time."),
                   nebenbei: wort(de: "Wer einen Koffer 🧳 zieht, belegt viel Speicher.", en: "Whoever pulls a suitcase 🧳 uses a lot of memory."))
    }

    static func verlauf(tag: Bool) -> Erklaerung {
        tag ? Erklaerung(titel: wort(de: "Die letzten 24 Stunden", en: "The last 24 hours"),
                         text: wort(de: "Rot heißt: Es wollten mehr rechnen, als Kerne da sind. Klick auf eine Stelle, dann siehst du in der Liste, wer es war.", en: "Red means more wanted to run than there are cores. Click a spot and the list shows who it was."))
            : Erklaerung(titel: wort(de: "Die letzten 10 Minuten", en: "The last 10 minutes"),
                         text: wort(de: "So viele standen an. Jede Farbe ist eine Bahn in der Halle.", en: "How many were in line. Each color is a lane in the hall."))
    }

    private static let geister = wort(de: "Unsichtbare Browser, die ein Test gestartet und nicht wieder beendet hat. Sie belegen weiter Speicher.", en: "Invisible browsers a test started and never closed. They keep using memory.")

    static let geisterbrowser = Erklaerung(titel: wort(de: "Geisterbrowser", en: "Ghost browsers"), text: geister)

    static func gegenstand(_ gegenstand: HallenAnsicht.Gegenstand, _ leitstand: Leitstand) -> Erklaerung? {
        guard let stand = leitstand.stand else { return nil }
        switch gegenstand {
        case .schalter(let nummer):
            guard leitstand.simulation.schalter.indices.contains(nummer) else { return nil }
            let schalter = leitstand.simulation.schalter[nummer], prozent = Int((schalter.auslastung * 100).rounded())
            return Erklaerung(titel: schalter.istLangsam ? wort(de: "Kern \(nummer + 1), ein langsamer 🐢", en: "Core \(nummer + 1), a slow one 🐢") : wort(de: "Kern \(nummer + 1), ein schneller 🐇", en: "Core \(nummer + 1), a fast one 🐇"),
                              text: wort(de: "Zu \(prozent) % beschäftigt.", en: "\(prozent)% busy.") + " " + (schalter.istLangsam
                                  ? wort(de: "Er spart Strom und bekommt vor allem, was nicht eilt.", en: "It saves power and mostly gets what is not urgent.")
                                  : wort(de: "Er ist für alles da, was schnell gehen soll.", en: "It is there for everything that should be quick.")), liegtDarueber: true)
        case .schild(let nummer):
            let bahn = leitstand.simulation.bahnen[nummer]
            guard let gruppe = bahn.gruppe else { return nil }
            guard !bahn.boardingBeendet else {
                return Erklaerung(titel: gruppe.titel, text: wort(de: "Hier ist kaum noch etwas zu tun. Gleich bekommt jemand anderes die Bahn.", en: "There is hardly anything left to do here. Someone else gets this lane next."), liegtDarueber: true)
            }
            let kerne = bahn.wollenRechnen == 0 ? wort(de: "Hier steht gerade niemand an.", en: "Nobody is in line here right now.")
                : bahn.verbrauch < 0.05 ? wort(de: "\(bahn.wollenRechnen) \(bahn.wollenRechnen == 1 ? "will rechnen, kommt" : "wollen rechnen, kommen") aber kaum dran.", en: "\(bahn.wollenRechnen) want\(bahn.wollenRechnen == 1 ? "s" : "") a core but hardly get\(bahn.wollenRechnen == 1 ? "s" : "") one.")
                : wort(de: "\(bahn.wollenRechnen) \(bahn.wollenRechnen == 1 ? "will rechnen und bekommt" : "wollen rechnen und bekommen zusammen") \(bahn.verbrauch.alsZahl) von \(stand.auslastung.count) Kernen.",
                             en: "\(bahn.wollenRechnen) want\(bahn.wollenRechnen == 1 ? "s" : "") a core and get\(bahn.wollenRechnen == 1 ? "s" : "") \(bahn.verbrauch.alsZahl) of \(stand.auslastung.count).")
            let hinten = bahn.stehtHinten ? wort(de: " Nur auf den langsamen 🐢.", en: " Slow cores only 🐢.") : ""
            let ohnePlatz = bahn.ohnePlatz == 0 ? "" : wort(de: " \(bahn.ohnePlatz) davon passen nicht mehr in die Bahn.", en: " \(bahn.ohnePlatz) of them do not fit in the lane.")
            let nebenbei = switch gruppe {
            case .geister: geister
            case .rest: wort(de: "Hier stehen alle, für die keine eigene Bahn frei ist.", en: "Everyone without a lane of their own lines up here.")
            default: wort(de: "Klick zeigt die Programme.", en: "Click to see the programs.")
            }
            return Erklaerung(titel: gruppe.titel, text: kerne + hinten + ohnePlatz, nebenbei: nebenbei, liegtDarueber: true)
        }
    }

    static let stehtHinten = Erklaerung(titel: wort(de: "Steht hinten 🐢", en: "At the back 🐢"), text: wort(de: "Rechnet nur auf den langsamen Kernen.", en: "Only uses the slow cores."))
    static let hatKoffer = Erklaerung(titel: wort(de: "Viel Speicher 🧳", en: "Lots of memory 🧳"), text: wort(de: "Mehr als ein halbes GB je Prozess. In der Halle zieht es einen Koffer.", en: "More than half a GB per process. In the hall it pulls a suitcase."))
    static let wirdErwartet = Erklaerung(titel: wort(de: "Sagt Bescheid 🔔", en: "Will let you know 🔔"), text: wort(de: "Ist es fertig, bekommst du eine Mitteilung.", en: "You get a notification when it is done."))

    static func platzwechsel(hinten: Bool, alle: Bool) -> Erklaerung {
        hinten ? Erklaerung(titel: alle ? wort(de: "Alle vorlassen", en: "Bring all forward") : wort(de: "Vorlassen", en: "Bring forward"), text: wort(de: "Darf dann wieder auf allen Kernen rechnen.", en: "May use all cores again."))
            : Erklaerung(titel: alle ? wort(de: "Alle nach hinten", en: "Send all to back") : wort(de: "Nach hinten", en: "Send to back"), text: wort(de: "Rechnet dann nur noch auf den langsamen Kernen 🐢. Es läuft weiter, nur langsamer.", en: "Only uses the slow cores 🐢 from then on. It keeps running, just slower."))
    }
}

/// Weiß, wessen Karte offen ist. Die erste wartet, ob der Zeiger bleibt. Wer von da zum Nächsten fährt, will auch das wissen und wartet nicht noch einmal.
@MainActor @Observable
final class Kartenzeiger {
    private(set) var offen: AnyHashable?
    @ObservationIgnored private var darunter: AnyHashable?
    @ObservationIgnored private var zuletztOffen = ContinuousClock.now - .seconds(60)
    @ObservationIgnored private var warten: Task<Void, Never>?

    func betritt(_ neuer: AnyHashable) {
        guard neuer != darunter else { return }
        darunter = neuer
        warten?.cancel()
        if offen != nil || zuletztOffen.duration(to: .now) < .milliseconds(500) {
            offen = neuer
        } else {
            warten = Task {
                try? await Task.sleep(for: .milliseconds(350))
                if !Task.isCancelled { offen = neuer }
            }
        }
    }

    func verlaesst(_ alter: AnyHashable) {
        guard alter == darunter else { return }
        darunter = nil
        warten?.cancel()
        if offen != nil { zuletztOffen = .now }
        offen = nil
    }
}

extension View {
    /// - Parameter ziel: Worauf die Karte zeigt, in dieser Ansicht. Ohne Angabe auf die ganze.
    func erklaert(_ erklaerung: Erklaerung, an ziel: CGRect? = nil) -> some View { modifier(BeimDrueberfahren(erklaerung: erklaerung, ziel: ziel)) }

    func karte(_ erklaerung: Erklaerung?, an ziel: CGRect? = nil) -> some View {
        anchorPreference(key: Karte.self, value: ziel.map { .rect($0) } ?? .bounds) { anker in erklaerung.map { Karte(erklaerung: $0, ziel: anker) } }
    }

    func zeigtKarten(_ zeiger: Kartenzeiger) -> some View {
        overlayPreferenceValue(Karte.self) { karte in
            GeometryReader { flaeche in
                if let karte {
                    Kartenplatz(ziel: flaeche[karte.ziel], liegtDarueber: karte.erklaerung.liegtDarueber) {
                        Kartenbild(erklaerung: karte.erklaerung)
                        Rectangle().fill(Kartenbild.farbe).frame(width: 11, height: 11).rotationEffect(.degrees(45))
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.12), value: karte == nil)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .environment(zeiger)
    }
}

private struct Karte: PreferenceKey {
    let erklaerung: Erklaerung
    let ziel: Anchor<CGRect>

    static let defaultValue: Karte? = nil
    static func reduce(value: inout Karte?, nextValue: () -> Karte?) { value = value ?? nextValue() }
}

private struct BeimDrueberfahren: ViewModifier {
    let erklaerung: Erklaerung
    let ziel: CGRect?
    @Environment(Kartenzeiger.self) private var zeiger
    @Namespace private var ich

    func body(content: Content) -> some View {
        content
            .onHover { if $0 { zeiger.betritt(ich) } else { zeiger.verlaesst(ich) } }
            .karte(zeiger.offen == AnyHashable(ich) ? erklaerung : nil, an: ziel)
            .accessibilityHint(erklaerung.text)
    }
}

private struct Kartenbild: View {
    static let farbe = Color(red: 0.16, green: 0.19, blue: 0.26)
    let erklaerung: Erklaerung

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(erklaerung.titel).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            Text(erklaerung.text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.88))
            if let nebenbei = erklaerung.nebenbei { Text(nebenbei).font(.system(size: 12)).foregroundStyle(Color(red: 0.7, green: 0.75, blue: 0.83)).padding(.top, 2) }
        }
        .lineSpacing(1.5).monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(Self.farbe, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.14)) }
        .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
    }
}

/// Mittig unter dem Ziel oder darüber, aber immer ganz im Fenster. Die Spitze zeigt trotzdem auf die Mitte.
private struct Kartenplatz: Layout {
    let ziel: CGRect
    let liegtDarueber: Bool
    private static let breite = 290.0, rand = 10.0, luft = 9.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in flaeche: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let karte = subviews[0], spitze = subviews[1]
        let groesse = karte.sizeThatFits(ProposedViewSize(width: Self.breite, height: nil))
        let passtDarunter = ziel.maxY + Self.luft + groesse.height + Self.rand <= flaeche.height
        let passtDarueber = ziel.minY - Self.luft - groesse.height >= Self.rand
        let oben = liegtDarueber ? passtDarueber || !passtDarunter : !passtDarunter && passtDarueber
        let x = min(max(ziel.midX - groesse.width / 2, Self.rand), flaeche.width - Self.rand - groesse.width)
        let y = oben ? ziel.minY - Self.luft - groesse.height : ziel.maxY + Self.luft
        karte.place(at: CGPoint(x: flaeche.minX + x, y: flaeche.minY + y), proposal: ProposedViewSize(groesse))
        let mitte = min(max(ziel.midX, x + 18), x + groesse.width - 18)
        spitze.place(at: CGPoint(x: flaeche.minX + mitte, y: flaeche.minY + (oben ? y + groesse.height - 1 : y + 1)), anchor: .center, proposal: .unspecified)
    }
}
