import Flughafen
import Foundation
import Gtk

/// Malt die Halle. Was sich selten ändert, bleibt als fertige Aufnahme liegen, jedes Bild ordnet nur die Leute neu ein.
@MainActor
final class HallenAnsicht {
    private(set) lazy var flaeche = Flaeche { [unowned self] in male($0, $1) }
    private var schalter: [Schalterbild] = []
    private var bahnen: [Bahnbild] = []
    private var kulisse: Kulisse?
    /// Bänder, Schilder und Theken, von hinten nach vorn.
    private var stehendes: [(tiefe: Double, male: (Leinwand) -> Void)] = []
    private var simulation: Simulation?
    private var figuren: [Figur.ID: Figurenbild] = [:]
    private var takt: guint = 0
    private var letztesBild = 0.0

    var gestreift: Int?
    var gewaehlt: Gruppe?
    var hervorgehoben: Posten.ID?
    /// Das Schild geht mit der Figur mit, bis der Zeiger sich wieder bewegt.
    var genannt: Figur? {
        didSet { if genannt?.id != oldValue?.id { namensschild = genannt.map(Bilder.namensschild) } }
    }
    private var namensschild: Bilder.Schild?

    var tageslicht = Tageslicht(abendrot: 0, nacht: 0)
    var istDunkel = true { didSet { if istDunkel != oldValue { kulisse = nil } } }
    var vorJedemBild: (Double) -> Void = { _ in }

    /// Der Arbeitsbereich sagt Bescheid, wenn vom Fenster nichts mehr zu sehen ist.
    var istZuSehen: Bool {
        guard gtk_widget_get_mapped(flaeche.widget) != 0, let ebene = gtk_widget_get_native(flaeche.widget), let fenster = gtk_native_get_surface(ebene) else { return false }
        return gdk_toplevel_get_state(fenster).rawValue & (GDK_TOPLEVEL_STATE_SUSPENDED.rawValue | GDK_TOPLEVEL_STATE_MINIMIZED.rawValue) == 0
    }

    func zeigeHand(_ an: Bool) { gtk_widget_set_cursor_from_name(flaeche.widget, an ? "pointer" : nil) }

    /// Mehr Bilder als nötig kosten nur Strom. Sechzig in der Sekunde schafft jeder Bildschirm, schnellere lassen welche aus.
    func laufe() {
        gtk_widget_add_tick_callback(flaeche.widget, { _, uhr, ansicht in
            let jetzt = Double(gdk_frame_clock_get_frame_time(uhr)) / 1_000_000
            let ansicht = Unmanaged<HallenAnsicht>.fromOpaque(ansicht!).takeUnretainedValue()
            MainActor.assumeIsolated { ansicht.naechstesBild(jetzt) }
            return G_SOURCE_CONTINUE_ZAHL
        }, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    private func naechstesBild(_ jetzt: Double) {
        guard jetzt - letztesBild > 1 / 62.0 else { return }
        vorJedemBild(jetzt - letztesBild)
        letztesBild = jetzt
    }

    // MARK: Wo etwas liegt

    private static let zuSehen = CGRect(x: 0, y: -Hallenplan.vorfeld, width: Hallenplan.groesse.width, height: Hallenplan.groesse.height + Hallenplan.vorfeld)

    private var lage: (massstab: Double, ursprung: CGPoint) {
        let breite = Double(gtk_widget_get_width(flaeche.widget)), hoehe = Double(gtk_widget_get_height(flaeche.widget))
        let massstab = min(breite / Self.zuSehen.width, hoehe / Self.zuSehen.height)
        return (massstab, CGPoint(x: breite / 2 - Self.zuSehen.midX * massstab, y: hoehe / 2 - Self.zuSehen.midY * massstab))
    }

    private func hallenpunkt(_ ort: CGPoint) -> CGPoint? {
        let (massstab, ursprung) = lage
        return massstab > 0 ? CGPoint(x: (ort.x - ursprung.x) / massstab, y: (ort.y - ursprung.y) / massstab) : nil
    }

    func bahn(bei ort: CGPoint) -> Int? { hallenpunkt(ort).flatMap(Hallenplan.bahn) }

    func figur(bei ort: CGPoint) -> Figur.ID? {
        guard let ziel = hallenpunkt(ort) else { return nil }
        return simulation?.personen.filter { Figurenbild.trifft(ziel, $0.ort) }.max { $0.ort.y < $1.ort.y }?.id
    }

    enum Gegenstand: Hashable { case schalter(Int), schild(Int) }

    func gegenstand(bei ort: CGPoint) -> Gegenstand? {
        let alle = schalter.indices.map(Gegenstand.schalter) + bahnen.indices.map(Gegenstand.schild)
        return alle.first { rahmen($0)?.contains(ort) ?? false }
    }

    func rahmen(_ gegenstand: Gegenstand) -> CGRect? {
        let teil = switch gegenstand {
        case .schalter(let nummer): schalter[nummer].schild
        case .schild(let nummer): bahnen[nummer].schild
        }
        guard let teil else { return nil }
        let (massstab, ursprung) = lage
        return CGRect(x: ursprung.x + teil.minX * massstab, y: ursprung.y + teil.minY * massstab, width: teil.width * massstab, height: teil.height * massstab)
    }

    // MARK: Was zu sehen ist

    func zeige(_ simulation: Simulation) {
        if schalter.count != simulation.schalter.count { baueAuf(simulation) }
        self.simulation = simulation
        flaeche.maleNeu()
    }

    func beschrifte(_ simulation: Simulation) {
        guard !schalter.isEmpty else { return }
        zip(bahnen, simulation.bahnen).forEach { $0.zeige($1) }
        zip(schalter, simulation.schalter).forEach { $0.beschrifte($1) }
    }

    private func baueAuf(_ simulation: Simulation) {
        schalter = simulation.schalter.enumerated().map { Schalterbild(nummer: $0, von: simulation.schalter.count, istLangsam: $1.istLangsam) }
        bahnen = (0..<Hallenplan.bahnen).map { Bahnbild($0, kerne: simulation.schalter.count) }
        kulisse = nil
        stehendes = schalter.map { schalter in (schalter.fuss.y, { schalter.male($0) }) } + bahnen.flatMap(\.stehendes)
        stehendes.sort { $0.tiefe < $1.tiefe }
    }

    private static var ruhig: Bool {
        var bewegt: gboolean = 1
        var wert = GValue()
        g_object_get_property(gtk_settings_get_default().roh.assumingMemoryBound(to: GObject.self), "gtk-enable-animations", &wert)
        bewegt = g_value_get_boolean(&wert)
        g_value_unset(&wert)
        return bewegt == 0
    }

    private func male(_ leinwand: Leinwand, _ groesse: CGSize) {
        guard let simulation else { return }
        let ruhig = Self.ruhig, licht = Tageslicht(abendrot: (tageslicht.abendrot * 24).rounded() / 24, nacht: (tageslicht.nacht * 24).rounded() / 24)
        if kulisse?.licht != licht { kulisse = Kulisse(licht, istDunkel: istDunkel, schalter, wie: kulisse) }
        let gewaehlte = gewaehlt.map(simulation.bahn)
        for (nummer, bahn) in bahnen.enumerated() { bahn.licht = nummer == gewaehlte ? 0.3 : nummer == gestreift ? 0.14 : 0 }
        for (nummer, bild) in schalter.enumerated() { bild.stelle(simulation.schalter[nummer], simulation.bedienung(nummer), ruhig: ruhig) }

        let (massstab, ursprung) = lage
        leinwand.ausschnitt(CGRect(origin: .zero, size: groesse)) {
            leinwand.an(ursprung, x: massstab, y: massstab) {
                kulisse?.male(leinwand, simulation)
                malePersonen(leinwand, simulation, ruhig: ruhig)
            }
        }
    }

    private func malePersonen(_ leinwand: Leinwand, _ simulation: Simulation, ruhig: Bool) {
        let gemeint = hervorgehoben.map { (bahn: simulation.bahn($0.gruppe), programm: $0.programm) }
        var geblieben: [Figur.ID: Figurenbild] = [:], schild: CGPoint?
        var naechstes = stehendes.startIndex
        for person in simulation.personen.sorted(by: { ($0.ort.y, $0.id) < ($1.ort.y, $1.id) }) {
            while naechstes < stehendes.endIndex, stehendes[naechstes].tiefe <= person.ort.y {
                stehendes[naechstes].male(leinwand)
                naechstes += 1
            }
            let bild = figuren[person.id] ?? Figurenbild(person.figur)
            geblieben[person.id] = bild
            let passt = gemeint.map { $0.bahn == person.figur.bahn && $0.programm == person.figur.programm } ?? true
            bild.male(leinwand, person, deckkraft: person.deckkraft * (passt ? 1 : 0.25), ruhig: ruhig)
            if person.id == genannt?.id { schild = person.ort }
        }
        stehendes[naechstes...].forEach { $0.male(leinwand) }
        figuren = geblieben
        if let schild, let namensschild { Figurenbild.maleBlase(leinwand, namensschild, ueber: schild) }
    }
}

private let G_SOURCE_CONTINUE_ZAHL: gboolean = 1

/// Ein Mensch mit dem Logo seines Programms auf dem Kopf, dazu Koffer und Spiegelbild.
@MainActor
private final class Figurenbild {
    private let koerper: Modelle.Bogen
    private let koerperImBoden: Modelle.Bogen?
    private let kopf: Bilder.Kopf
    private let koffer: Double
    private let istGeist: Bool
    private static let kopfhoehe = 18.0
    /// Hier zeigt eine Sprechblase auf den Kopf.
    private static let blasenspitze = -kopfhoehe - Bilder.kopfGroesse.height + 9
    private static let kopfrahmen = CGRect(origin: CGPoint(x: -Bilder.kopfGroesse.width / 2, y: -Bilder.kopfGroesse.height), size: Bilder.kopfGroesse)

    init(_ figur: Figur) {
        koerper = Modelle.reisende(figur)
        koerperImBoden = figur.istGeist ? nil : Modelle.imBoden(figur)
        kopf = Bilder.kopf(figur.programm, hoehe: Self.kopfhoehe)
        koffer = figur.koffer
        istGeist = figur.istGeist
    }

    static func trifft(_ ziel: CGPoint, _ ort: CGPoint) -> Bool { kopfrahmen.offsetBy(dx: ort.x, dy: ort.y - kopfhoehe).union(CGRect(x: ort.x, y: ort.y, width: 0, height: 0)).contains(ziel) }

    static func maleBlase(_ leinwand: Leinwand, _ blase: Bilder.Schild, ueber ort: CGPoint) {
        leinwand.zeige(blase.bild, in: CGRect(origin: CGPoint(x: ort.x - blase.groesse.width / 2, y: ort.y + blasenspitze - blase.groesse.height), size: blase.groesse))
    }

    func male(_ leinwand: Leinwand, _ person: Person, deckkraft: Double, ruhig: Bool) {
        let ort = person.ort, takt = person.gelaufen / 44
        let zelle = ruhig || person.schwung < 0.05 ? 0 : Modelle.schritt(takt, blick: Modelle.blick(nach: person.richtung))
        let kofferplatz = koffer > 0 ? person.kofferplatz : .zero
        let kofferzelle = koffer > 0 ? Modelle.blick(nach: CGVector(dx: -kofferplatz.dx, dy: -kofferplatz.dy), von: 16) : 0
        leinwand.deckend(deckkraft) {
            leinwand.an(ort) {
                // Nur der blanke Boden spiegelt, der Teppich in den Bahnen nicht.
                let spiegelung = Double(Modelle.spiegelung) * max(0, min(1, (Hallenplan.bahnBeginn - ort.y) / 40))
                if let koerperImBoden, spiegelung > 0 {
                    leinwand.an(.zero, y: -1) {
                        leinwand.deckend(spiegelung) { leinwand.zelle(koerperImBoden, zelle, bei: .zero) }
                        leinwand.deckend(spiegelung) { leinwand.zeige(kopf.imBoden, in: Self.kopfrahmen.offsetBy(dx: 0, dy: -Self.kopfhoehe)) }
                        if koffer > 0 { leinwand.deckend(spiegelung) { maleKoffer(leinwand, Modelle.kofferImBoden, kofferzelle, bei: CGPoint(x: kofferplatz.dx, y: -kofferplatz.dy)) } }
                    }
                }
                let davor = kofferplatz.dy >= 0, kofferort = CGPoint(x: kofferplatz.dx, y: kofferplatz.dy)
                if koffer > 0, !davor { maleKoffer(leinwand, Modelle.koffer, kofferzelle, bei: kofferort) }
                leinwand.zelle(koerper, zelle, bei: .zero)
                let wippen = zelle == 0 ? 0 : person.schwung
                leinwand.an(CGPoint(x: 0, y: -Self.kopfhoehe - abs(cos(takt * 2 * .pi)) * 1.2 * wippen), winkel: sin(takt * 2 * .pi) * 0.05 * wippen) {
                    leinwand.deckend(istGeist ? 0.8 : 1) { leinwand.zeige(kopf.bild, in: Self.kopfrahmen) }
                }
                if koffer > 0, davor { maleKoffer(leinwand, Modelle.koffer, kofferzelle, bei: kofferort) }
                if let ansage = person.ansage, let blase = Bilder.ansagen[ansage] { leinwand.deckend(min(1, person.ansageAlter / 0.2)) { Self.maleBlase(leinwand, blase, ueber: .zero) } }
            }
        }
    }

    private func maleKoffer(_ leinwand: Leinwand, _ bogen: Modelle.Bogen, _ zelle: Int, bei ort: CGPoint) {
        leinwand.an(ort, x: koffer, y: koffer) { leinwand.zelle(bogen, zelle, bei: .zero) }
    }
}
