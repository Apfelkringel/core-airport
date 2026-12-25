import Flughafen
import Foundation
import Gtk

@MainActor
final class Spalte {
    static let breite = 320.0, rand = 8.0
    let widget: Widget
    private let leitstand: Leitstand
    private let karten: Karten
    private let punkt: Flaeche
    private let ueberschrift = Bau.text("", "spaltentitel")
    private let zurueck: Widget, davor: Widget, danach: Widget, alle: Widget
    private let masse = Bau.zeile().klassen("linked", "masse")
    private let massname = Bau.text(wort(de: "wollten rechnen", en: "wanted a core"), "nebensache")
    private let reihe = Bau.saeule(abstand: 4).klassen("reihe")
    private let rolle = gtk_scrolled_window_new()!
    private var knoepfe: [(Mass, Widget)] = []
    private var zeilen: [Posten.ID: Zeile] = [:]
    private var gezeigt: Auswahl?
    private var zuletztAufgeklappt: Posten.ID?

    private struct Auswahl: Equatable {
        let gruppe: Gruppe?
        let mass: Mass
        let rueckblick: Date?
    }

    init(_ leitstand: Leitstand, _ karten: Karten) {
        (self.leitstand, self.karten) = (leitstand, karten)
        punkt = Flaeche { leinwand, groesse in
            guard let gruppe = leitstand.gewaehlt else { return }
            let kreis = CGRect(origin: .zero, size: groesse)
            leinwand.ausschnitt(kreis, ecken: groesse.width / 2) { leinwand.flaeche(kreis, Farben.bahnen[leitstand.bahn(gruppe)]) }
        }
        gtk_widget_set_size_request(punkt.widget, 10, 10)
        gtk_widget_set_valign(punkt.widget, GTK_ALIGN_CENTER)
        gtk_label_set_ellipsize(ueberschrift.offen, PANGO_ELLIPSIZE_END)
        davor = Bau.symbolknopf("go-previous-symbolic", wort(de: "Davor", en: "Earlier")) { leitstand.blickeZurueck(auf: leitstand.nachbar(-1)) }
        danach = Bau.symbolknopf("go-next-symbolic", wort(de: "Danach", en: "Later")) { leitstand.blickeZurueck(auf: leitstand.nachbar(1)) }
        zurueck = Bau.symbolknopf("window-close-symbolic", "") { if leitstand.rueckblick != nil { leitstand.blickeZurueck(auf: nil) } else { leitstand.gewaehlt = nil } }
        let platzhalter = Bau.zeile()
        gtk_widget_set_hexpand(platzhalter, 1)
        alle = Bau.knopf("", "klein") {
            let liste = leitstand.liste
            leitstand.stelle(liste, hinten: !liste.filter(\.istAngreifbar).allSatisfy(\.stehtHinten))
        }
        let kopf = Bau.zeile(abstand: 8, davor, danach, punkt.widget, ueberschrift, zurueck, platzhalter, alle).klassen("spaltenkopf")

        var erster: Widget?
        for (mass, name) in [(Mass.kerne, wort(de: "Kerne", en: "Cores")), (.speicher, wort(de: "Speicher", en: "Memory")), (.heute, wort(de: "Heute", en: "Today"))] {
            let knopf = gtk_toggle_button_new_with_label(name)!
            gtk_widget_set_hexpand(knopf, 1)
            if let erster { gtk_toggle_button_set_group(knopf.als(GtkToggleButton.self), erster.als(GtkToggleButton.self)) } else { erster = knopf }
            bei("toggled", von: knopf) { if gtk_toggle_button_get_active(knopf.als(GtkToggleButton.self)) != 0, leitstand.mass != mass { leitstand.mass = mass } }
            Bau.fuege(knopf, in: masse)
            knoepfe.append((mass, knopf))
        }
        gtk_widget_set_halign(massname, GTK_ALIGN_END)
        gtk_widget_set_hexpand(massname, 1)

        gtk_scrolled_window_set_policy(rolle.offen, GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC)
        gtk_scrolled_window_set_child(rolle.offen, reihe)
        gtk_widget_set_vexpand(rolle, 1)
        let inhalt = Bau.saeule(kopf, Bau.zeile(masse, massname).klassen("massleiste"), rolle).klassen("spalte")
        gtk_widget_set_size_request(inhalt, Int32(Self.breite), -1)

        widget = gtk_revealer_new()
        gtk_revealer_set_transition_type(widget.offen, GTK_REVEALER_TRANSITION_TYPE_SLIDE_LEFT)
        gtk_revealer_set_transition_duration(widget.offen, 300)
        gtk_revealer_set_child(widget.offen, inhalt)
        // Sonst nähme sie sich so viel Platz wie die Halle, weil sich darin etwas ausdehnt.
        gtk_widget_set_hexpand(widget, 0)

        let maus = gtk_event_controller_motion_new()!
        bei("motion", von: maus) { leitstand.zeigerInListeBewegt = .now }
        gtk_widget_add_controller(inhalt, maus)
        karten.erklaere(alle) { .platzwechsel(hinten: leitstand.liste.filter(\.istAngreifbar).allSatisfy(\.stehtHinten), alle: true) }
        beobachte { [unowned self] in richteDich() }
    }

    private func richteDich() {
        gtk_revealer_set_reveal_child(widget.offen, leitstand.spalteOffen.zahl)
        let liste = leitstand.liste, rueckblick = leitstand.rueckblick, gruppe = leitstand.gewaehlt
        davor.zeige(rueckblick != nil)
        danach.zeige(rueckblick != nil)
        gtk_widget_set_sensitive(davor, (leitstand.nachbar(-1) != nil).zahl)
        gtk_widget_set_sensitive(danach, (leitstand.nachbar(1) != nil).zahl)
        punkt.widget.zeige(rueckblick == nil && gruppe != nil)
        punkt.maleNeu()
        zurueck.zeige(rueckblick != nil || gruppe != nil)
        Bau.benenne(zurueck, rueckblick != nil ? wort(de: "Zurück zu jetzt", en: "Back to now") : wort(de: "Alle Bahnen zeigen", en: "Show all lanes"))
        if let rueckblick {
            let beginn = rueckblick.beginn.alsUhrzeit, ende = rueckblick.ende.alsUhrzeit
            Bau.setze(beginn == ende ? beginn : "\(beginn)–\(ende)", in: ueberschrift)
        } else {
            Bau.setze(gruppe?.titel ?? wort(de: "Alle Bahnen", en: "All lanes"), in: ueberschrift)
        }
        let angreifbare = liste.filter(\.istAngreifbar)
        alle.zeige(gruppe != nil && !angreifbare.isEmpty)
        Bau.setze(angreifbare.allSatisfy(\.stehtHinten) ? wort(de: "Alle vorlassen", en: "Bring all forward") : wort(de: "Alle nach hinten", en: "Send all to back"), auf: alle)
        masse.zeige(rueckblick == nil)
        massname.zeige(rueckblick != nil)
        for (mass, knopf) in knoepfe where mass == leitstand.mass { gtk_toggle_button_set_active(knopf.als(GtkToggleButton.self), 1) }
        zeige(leitstand.inhalte(liste))
    }

    private func zeige(_ inhalte: [Inhalt]) {
        var ueberzaehlige = zeilen, vorige: Widget?
        for inhalt in inhalte {
            let zeile = zeilen[inhalt.id] ?? neueZeile(inhalt.id)
            ueberzaehlige[inhalt.id] = nil
            zeile.zeige(inhalt, istOffen: leitstand.aufgeklappt == inhalt.id)
            if gtk_widget_get_prev_sibling(zeile.widget) != vorige { gtk_box_reorder_child_after(reihe.als(GtkBox.self), zeile.widget, vorige) }
            vorige = zeile.widget
        }
        for (id, zeile) in ueberzaehlige {
            zeile.verschwinde()
            gtk_box_remove(reihe.als(GtkBox.self), zeile.widget)
            zeilen[id] = nil
        }
        // Eine andere Auswahl ist eine andere Liste. Sie beginnt oben.
        let auswahl = Auswahl(gruppe: leitstand.gewaehlt, mass: leitstand.mass, rueckblick: leitstand.rueckblick?.beginn)
        if auswahl != gezeigt { gtk_adjustment_set_value(gtk_scrolled_window_get_vadjustment(rolle.offen), 0) }
        gezeigt = auswahl
        if leitstand.aufgeklappt != zuletztAufgeklappt, let offene = leitstand.aufgeklappt { rolleZu(offene) }
        zuletztAufgeklappt = leitstand.aufgeklappt
    }

    private func neueZeile(_ id: Posten.ID) -> Zeile {
        let neu = Zeile(id, leitstand, karten)
        zeilen[id] = neu
        Bau.fuege(neu.widget, in: reihe)
        return neu
    }

    /// Erst nach dem nächsten Anordnen steht fest, wo die Zeile liegt.
    private func rolleZu(_ id: Posten.ID) {
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            guard let zeile = zeilen[id]?.widget else { return }
            var ort = graphene_point_t(), null = CGPoint.zero.graphene
            let balken = gtk_scrolled_window_get_vadjustment(rolle.offen), sichtbar = gtk_adjustment_get_page_size(balken), oben = gtk_adjustment_get_value(balken)
            guard gtk_widget_compute_point(zeile, reihe, &null, &ort) != 0 else { return }
            let hoehe = Double(gtk_widget_get_height(zeile))
            if Double(ort.y) < oben { gtk_adjustment_set_value(balken, Double(ort.y)) } else if Double(ort.y) + hoehe > oben + sichtbar { gtk_adjustment_set_value(balken, Double(ort.y) + hoehe - sichtbar + 12) }
        }
    }
}

@MainActor
private final class Zeile {
    let widget: Widget
    private let id: Posten.ID
    private let leitstand: Leitstand
    private let karten: Karten
    private let herkunft = Bau.text("", "herkunft"), wert = Bau.text("", "wert")
    private let schildkroete = Bau.text("🐢", "zeichen"), koffer = Bau.text("🧳", "zeichen"), glocke = Bau.text("🔔", "zeichen")
    private let mitte: Widget
    private var hintergrund: Flaeche!
    private var einzelheiten: Einzelheiten?
    private var inhalt: Inhalt?

    init(_ id: Posten.ID, _ leitstand: Leitstand, _ karten: Karten) {
        (self.id, self.leitstand, self.karten) = (id, leitstand, karten)
        let logo = gtk_image_new_from_paintable(Logos.bild(id.programm).zeiger)!
        gtk_image_set_pixel_size(logo.offen, 28)
        let name = Bau.text(id.programm.titel, "name")
        for label in [name, herkunft] { gtk_label_set_ellipsize(label.offen, label == name ? PANGO_ELLIPSIZE_END : PANGO_ELLIPSIZE_MIDDLE) }
        let texte = Bau.saeule(abstand: 1, Bau.zeile(abstand: 5, name, schildkroete, koffer, glocke), herkunft)
        gtk_widget_set_valign(texte, GTK_ALIGN_CENTER)
        gtk_widget_set_hexpand(texte, 1)
        let kopf = gtk_button_new()!.klassen("flat", "zeilenkopf")
        gtk_button_set_child(kopf.als(GtkButton.self), Bau.zeile(abstand: 10, logo, texte, wert))
        bei("clicked", von: kopf) { leitstand.aufgeklappt = leitstand.aufgeklappt == id ? nil : id }
        mitte = Bau.saeule(abstand: 6, kopf).klassen("zeile")

        widget = gtk_overlay_new()
        gtk_widget_set_overflow(widget, GTK_OVERFLOW_HIDDEN)
        gtk_widget_add_css_class(widget, "zeilenrahmen")
        hintergrund = Flaeche { [weak self] in self?.male($0, $1) }
        gtk_overlay_set_child(widget.offen, hintergrund.widget)
        gtk_overlay_add_overlay(widget.offen, mitte)
        gtk_overlay_set_measure_overlay(widget.offen, mitte, 1)

        karten.erklaere(schildkroete) { .stehtHinten }
        karten.erklaere(koffer) { .hatKoffer }
        karten.erklaere(glocke) { .wirdErwartet }
        let maus = gtk_event_controller_motion_new()!
        bei("enter", von: maus) { leitstand.halle.hervorgehoben = id }
        bei("leave", von: maus) { if leitstand.halle.hervorgehoben == id { leitstand.halle.hervorgehoben = nil } }
        gtk_widget_add_controller(widget, maus)
    }

    func zeige(_ neu: Inhalt, istOffen: Bool) {
        if neu != inhalt {
            inhalt = neu
            Bau.setze(neu.herkunft ?? "", in: herkunft)
            herkunft.zeige(neu.herkunft != nil)
            Bau.setze(neu.wert, in: wert)
            schildkroete.zeige(neu.stehtHinten)
            koffer.zeige(neu.hatKoffer)
            glocke.zeige(neu.wirdErwartet)
            hintergrund.maleNeu()
        }
        if istOffen != (einzelheiten != nil) {
            if let alte = einzelheiten {
                alte.verschwinde()
                gtk_box_remove(mitte.als(GtkBox.self), alte.widget)
                einzelheiten = nil
            } else {
                let neue = Einzelheiten(id, leitstand, karten)
                Bau.fuege(neue.widget, in: mitte)
                einzelheiten = neue
            }
            hintergrund.maleNeu()
        }
        einzelheiten?.richteDich()
    }

    func verschwinde() {
        einzelheiten?.verschwinde()
        [schildkroete, koffer, glocke].forEach(karten.vergiss)
        if leitstand.halle.hervorgehoben == id { leitstand.halle.hervorgehoben = nil }
    }

    private func male(_ leinwand: Leinwand, _ groesse: CGSize) {
        guard let inhalt else { return }
        leinwand.flaeche(CGRect(origin: .zero, size: groesse), Farben.weiss.deckend(einzelheiten == nil ? 0.045 : 0.1))
        guard inhalt.anteil > 0 else { return }
        let farbe = Farben.bahnen[inhalt.bahn], balken = CGRect(x: 0, y: 0, width: groesse.width * inhalt.anteil, height: groesse.height)
        leinwand.verlauf(balken, von: farbe.deckend(0.18), bis: farbe.deckend(0.42))
        leinwand.flaeche(CGRect(x: balken.maxX - 2, y: 0, width: 2, height: balken.height), farbe)
    }
}

@MainActor
private final class Einzelheiten {
    let widget = Bau.saeule(abstand: 6).klassen("einzelheiten")
    private let id: Posten.ID
    private let leitstand: Leitstand
    private let karten: Karten
    private let angaben = Bau.text("", "angabe"), starter = Bau.text("", "angabe"), ordner: Widget, herkunft: Widget
    private let platz: Widget, ende: Widget, verabschiedet = Bau.text(wort(de: "wird beendet", en: "quitting"), "angabe"), knoepfe: Widget
    private let bescheid: Widget, dauerhaft: Widget

    init(_ id: Posten.ID, _ leitstand: Leitstand, _ karten: Karten) {
        (self.id, self.leitstand, self.karten) = (id, leitstand, karten)
        gtk_label_set_ellipsize(angaben.offen, PANGO_ELLIPSIZE_END)
        ordner = Bau.knopf("", "flat", "ordner") { leitstand.posten(id).ordner.map(Self.oeffne) }
        if let label = gtk_button_get_child(ordner.als(GtkButton.self)) { gtk_label_set_ellipsize(label.offen, PANGO_ELLIPSIZE_MIDDLE) }
        herkunft = Bau.zeile(abstand: 5, starter, ordner)
        platz = Bau.knopf("", "klein") { leitstand.stelle([leitstand.posten(id)], hinten: !leitstand.posten(id).stehtHinten) }
        ende = Bau.knopf("", "klein") { leitstand.frage = [leitstand.posten(id)] }
        knoepfe = Bau.zeile(abstand: 8, platz, ende, verabschiedet)
        bescheid = Bau.haken(wort(de: "Bescheid sagen, wenn fertig", en: "Tell me when it’s done")) { leitstand.erwarte(leitstand.posten(id), $0) }
        dauerhaft = Bau.haken(wort(de: "Auch nach einem Neustart", en: "After a restart too")) { leitstand.lass(leitstand.posten(id), dauerhaftHinten: $0) }
        [angaben, herkunft, knoepfe, bescheid, dauerhaft].forEach { Bau.fuege($0, in: widget) }
        karten.erklaere(platz) { .platzwechsel(hinten: leitstand.posten(id).stehtHinten, alle: false) }
    }

    func verschwinde() { karten.vergiss(platz) }

    private static func oeffne(_ ordner: String) {
        let ziel = g_file_new_for_path(ordner)!, starter = gtk_file_launcher_new(ziel)!
        gtk_file_launcher_launch(starter, nil, nil, nil, nil)
        g_object_unref(starter.roh)
        g_object_unref(ziel.roh)
    }

    func richteDich() {
        let posten = leitstand.posten(id), pfad = posten.ordner.flatMap { $0 == "/" ? nil : $0 }
        Bau.setze(leitstand.angaben(posten).joined(separator: "   "), in: angaben)
        herkunft.zeige(posten.starter != nil || pfad != nil)
        starter.zeige(posten.starter != nil)
        if let von = posten.starter { Bau.setze(wort(de: "von \(von.titel)", en: "from \(von.titel)") + (pfad == nil ? "" : " ·"), in: starter) }
        ordner.zeige(pfad != nil)
        if let pfad {
            Bau.setze(pfad.alsKurzerPfad, auf: ordner)
            Bau.benenne(ordner, wort(de: "\(pfad) öffnen", en: "Open \(pfad)"))
        }
        knoepfe.zeige(posten.istAngreifbar)
        Bau.setze(posten.stehtHinten ? wort(de: "Vorlassen", en: "Bring forward") : wort(de: "Nach hinten", en: "Send to back"), auf: platz)
        let abschied = leitstand.abschied(posten)
        ende.zeige(abschied != .laeuft)
        verabschiedet.zeige(abschied == .laeuft)
        Bau.setze(abschied == .klemmt ? wort(de: "Sofort beenden …", en: "Force quit…") : wort(de: "Beenden …", en: "Quit…"), auf: ende)
        bescheid.zeige(posten.istAngreifbar && !id.programm.istApp)
        Bau.stelle(bescheid, leitstand.wirdErwartet(id))
        dauerhaft.zeige(posten.istAngreifbar && posten.stehtHinten)
        Bau.stelle(dauerhaft, leitstand.bleibtHinten(posten))
    }
}
