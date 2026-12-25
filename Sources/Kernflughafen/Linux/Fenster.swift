import Flughafen
import Foundation
import Gtk

@MainActor
final class Fenster {
    let fenster: Widget
    private let leitstand: Leitstand
    private let karten: Karten
    private let tafel: Tafel
    private let spalte: Spalte
    private let flaeche: Widget
    private var gefragt: Widget?

    init(_ app: UnsafeMutablePointer<GtkApplication>, _ leitstand: Leitstand) {
        self.leitstand = leitstand
        let kasten = Bau.saeule()
        karten = Karten(leitstand.karten, in: kasten)
        spalte = Spalte(leitstand, karten)
        tafel = Tafel(leitstand, karten)
        let halle = leitstand.halle.flaeche.widget
        gtk_widget_set_hexpand(halle, 1)
        gtk_widget_set_vexpand(halle, 1)
        flaeche = Bau.zeile(halle, spalte.widget)
        Bau.fuege(tafel.widget, in: kasten)
        Bau.fuege(flaeche, in: kasten)
        gtk_widget_set_size_request(kasten, 1100, 720)

        fenster = adw_application_window_new(app)
        gtk_window_set_title(fenster.als(GtkWindow.self), wort(de: "Kernflughafen", en: "Core Airport"))
        gtk_window_set_default_size(fenster.als(GtkWindow.self), 1480, 890)
        adw_application_window_set_content(fenster.als(AdwApplicationWindow.self), kasten)
        for (hoechstens, breite) in [(1560.0, Int32(150)), (1240, 0)] {
            let bedingung = adw_breakpoint_condition_new_length(ADW_BREAKPOINT_CONDITION_MAX_WIDTH, hoechstens, ADW_LENGTH_UNIT_PX), stufe = adw_breakpoint_new(bedingung)!
            bei("apply", von: stufe) { [tafel] in tafel.verlaufsbreite = breite }
            bei("unapply", von: stufe) { [tafel] in tafel.verlaufsbreite = breite == 0 ? 150 : 250 }
            adw_application_window_add_breakpoint(fenster.als(AdwApplicationWindow.self), stufe)
        }
        bedieneHalle(halle)
        beobachte { [unowned self] in
            gtk_widget_set_opacity(flaeche, leitstand.istLive ? 1 : 0.4)
            frage(leitstand.frage)
        }
    }

    private func bedieneHalle(_ halle: Widget) {
        let maus = gtk_event_controller_motion_new()!, klick = gtk_gesture_click_new()!
        bei("motion", von: maus, mitAngaben: { [leitstand] in
            leitstand.zeige(auf: CGPoint(x: g_value_get_double($0 + 1), y: g_value_get_double($0 + 2)))
            return false
        })
        bei("leave", von: maus) { [leitstand] in leitstand.zeige(auf: nil) }
        bei("released", von: klick, mitAngaben: { [leitstand] in
            leitstand.waehle(bei: CGPoint(x: g_value_get_double($0 + 2), y: g_value_get_double($0 + 3)))
            return false
        })
        gtk_widget_add_controller(halle, maus)
        gtk_widget_add_controller(halle, klick)
        karten.gegenstand = { [leitstand] offen in
            guard let gegenstand = offen as? HallenAnsicht.Gegenstand, let rahmen = leitstand.halle.rahmen(gegenstand), let erklaerung = Erklaerung.gegenstand(gegenstand, leitstand) else { return nil }
            return (halle, rahmen, erklaerung)
        }
        sage_bildschirmleser(halle, GTK_ACCESSIBLE_PROPERTY_LABEL, wort(de: "Warteschlangen vor den Kernen", en: "Queues in front of the CPU cores"))
        beobachte { [leitstand] in
            _ = leitstand.anzeige
            let text = leitstand.bahnen.compactMap { bahn in bahn.gruppe.map { "\($0.titel): \(bahn.wollenRechnen)" } }.joined(separator: ", ")
            sage_bildschirmleser(halle, GTK_ACCESSIBLE_PROPERTY_DESCRIPTION, text)
        }
    }

    private func frage(_ posten: [Posten]) {
        guard !posten.isEmpty else { return }
        guard gefragt == nil else { return }
        let frage = leitstand.rueckfrage, dialog = UnsafeMutableRawPointer(adw_alert_dialog_new(frage.titel, frage.hinweis)!).assumingMemoryBound(to: GtkWidget.self)
        gefragt = dialog
        let meldung = dialog.als(AdwAlertDialog.self)
        adw_alert_dialog_add_response(meldung, "nein", wort(de: "Abbrechen", en: "Cancel"))
        adw_alert_dialog_add_response(meldung, "ja", frage.knopf)
        adw_alert_dialog_set_response_appearance(meldung, "ja", ADW_RESPONSE_DESTRUCTIVE)
        adw_alert_dialog_set_close_response(meldung, "nein")
        bei("response", von: dialog, mitAngaben: { [unowned self] in
            let ja = g_value_get_string($0 + 1).map { String(cString: $0) } == "ja"
            gefragt = nil
            leitstand.frage = []
            if ja { posten.forEach(leitstand.beende) }
            return false
        })
        adw_dialog_present(dialog.als(AdwDialog.self), fenster)
    }
}

/// Der Kopf des Fensters. Er ist zugleich die Titelleiste.
@MainActor
private final class Tafel {
    let widget: Widget
    private let leitstand: Leitstand
    private let lage = gtk_button_new()!.klassen("flat", "lage"), lagetext = Bau.text()
    private let geister: Widget
    private let zahlen: Widget
    private let schalter = gtk_switch_new()!, wirkung = Bau.text("", "nebensache")
    private let verlauf: Verlaufsbild
    private let werte: [Widget]
    private let klappe: Widget
    private var geisterkarte = false

    var verlaufsbreite: Int32 = 250 {
        didSet {
            verlauf.widget.zeige(verlaufsbreite > 0)
            gtk_widget_set_size_request(verlauf.widget, verlaufsbreite, -1)
        }
    }

    init(_ leitstand: Leitstand, _ karten: Karten) {
        self.leitstand = leitstand
        gtk_label_set_ellipsize(lagetext.offen, PANGO_ELLIPSIZE_END)
        gtk_button_set_child(lage.als(GtkButton.self), lagetext)
        gtk_widget_set_valign(lage, GTK_ALIGN_CENTER)
        geister = Bau.knopf(wort(de: "Beenden", en: "Quit"), "klein") { if case .geister(_, _, let laufende) = leitstand.lage { leitstand.frage = laufende } }
        bei("clicked", von: lage) {
            switch leitstand.lage {
            case .speicherKnapp(_, let gruppe):
                leitstand.mass = .speicher
                leitstand.zeige(gruppe)
            case .amMeisten(_, let gruppe): leitstand.zeige(gruppe)
            default: break
            }
        }
        karten.erklaere(lage) { if case .geister = leitstand.lage { .geisterbrowser } else { nil } }

        gtk_widget_set_valign(schalter, GTK_ALIGN_CENTER)
        bei("notify::active", von: schalter) { [schalter] in
            let an = gtk_switch_get_active(schalter.offen) != 0
            if leitstand.appsZuerst != an { leitstand.appsZuerst = an }
        }
        let name = Bau.text(wort(de: "Meine Apps zuerst", en: "My apps first"), "vorrangname")
        gtk_label_set_mnemonic_widget(name.offen, schalter)
        let vorrang = Bau.zeile(abstand: 10, schalter, Bau.saeule(abstand: 2, name, wirkung))
        gtk_widget_set_valign(vorrang, GTK_ALIGN_CENTER)
        gtk_widget_set_size_request(vorrang, 184, -1)
        karten.erklaere(vorrang) { .vorrang(leitstand) }

        verlauf = Verlaufsbild(leitstand, karten)
        gtk_widget_set_size_request(verlauf.widget, 250, -1)
        let zahlen = Bau.zeile(abstand: 24, vorrang, verlauf.widget)
        var werte: [Widget] = []
        func zahl(_ name: String, _ erklaerung: @escaping () -> Erklaerung?) {
            let wert = Bau.text("", "zahl"), feld = Bau.saeule(abstand: 1, Bau.text(name, "nebensache"), wert)
            gtk_widget_set_valign(feld, GTK_ALIGN_CENTER)
            karten.erklaere(feld, erklaerung)
            Bau.fuege(feld, in: zahlen)
            werte.append(wert)
        }
        zahl(wort(de: "wollen rechnen", en: "want a core")) { leitstand.stand.map { .wollenRechnen(leitstand.anzeige.wollenRechnen, kerne: $0.auslastung.count) } }
        zahl(wort(de: "Kerne beschäftigt", en: "cores busy")) {
            leitstand.stand.map { .beschaeftigt($0.auslastung.reduce(0, +).alsZahl, kerne: $0.auslastung.count, langsame: leitstand.simulation.schalter.count(where: \.istLangsam)) }
        }
        zahl(wort(de: "ausgelagert", en: "swapped out")) { leitstand.stand.map { .ausgelagert($0.ausgelagertGB) } }
        (self.zahlen, self.werte) = (zahlen, werte)

        klappe = Bau.symbolknopf("sidebar-show-right-symbolic", "") { leitstand.spalteOffen.toggle() }
        let menue = gtk_menu_button_new()!.klassen("flat", "symbolknopf")
        gtk_menu_button_set_icon_name(menue.offen, "open-menu-symbolic")
        gtk_widget_set_valign(menue, GTK_ALIGN_CENTER)
        Bau.benenne(menue, wort(de: "Hauptmenü", en: "Main menu"))
        let eintraege = g_menu_new()
        for (text, aktion) in [(wort(de: "Bei Stau melden", en: "Notify Me About Jams"), "app.bei-stau"), (wort(de: "Über Kernflughafen", en: "About Core Airport"), "app.ueber"), (wort(de: "Beenden", en: "Quit"), "app.beenden")] {
            g_menu_append(eintraege, text, aktion)
        }
        gtk_menu_button_set_menu_model(menue.offen, UnsafeMutableRawPointer(eintraege!).assumingMemoryBound(to: GMenuModel.self))

        // Links stehen nur bei manchen Knöpfe des Fensters. Ohne sie bliebe eine Lücke.
        let links = gtk_window_controls_new(GTK_PACK_START)!
        links.zeige(false)
        bei("notify::empty", von: links) { links.zeige(gtk_window_controls_get_empty(links.offen) == 0) }
        let platzhalter = Bau.zeile(), knoepfe = Bau.zeile(abstand: 2, klappe, menue, gtk_window_controls_new(GTK_PACK_END))
        gtk_widget_set_hexpand(platzhalter, 1)
        widget = gtk_window_handle_new()
        gtk_window_handle_set_child(widget.offen, Bau.zeile(abstand: 24, links, Bau.zeile(abstand: 14, lage, geister), platzhalter, zahlen, knoepfe).klassen("tafel"))
        beobachte { [unowned self] in richteDich() }
    }

    private func richteDich() {
        let (text, ton) = switch leitstand.lage {
        case .haengt(let text): (text, "haengt")
        case .schlicht(let text): (text, "schlicht")
        case .geister(let lang, _, _): (lang, "geister")
        case .speicherKnapp(let text, _): (text, "knapp")
        case .amMeisten(let text, _): (text, "waehlbar")
        }
        Bau.setze(text, in: lagetext)
        for klasse in ["haengt", "schlicht", "geister", "knapp", "waehlbar"] { if klasse == ton { gtk_widget_add_css_class(lage, klasse) } else { gtk_widget_remove_css_class(lage, klasse) } }
        if case .geister(_, _, let laufende) = leitstand.lage { geister.zeige(!laufende.isEmpty) } else { geister.zeige(false) }

        if gtk_switch_get_active(schalter.offen) != leitstand.appsZuerst.zahl { gtk_switch_set_active(schalter.offen, leitstand.appsZuerst.zahl) }
        Bau.setze(leitstand.wirkung, in: wirkung)
        zahlen.zeige(leitstand.stand != nil)
        if let stand = leitstand.stand {
            let texte = ["\(leitstand.anzeige.wollenRechnen)", "\(stand.auslastung.reduce(0, +).alsZahl)" + wort(de: " von ", en: " of ") + "\(stand.auslastung.count)", "\(stand.ausgelagertGB.alsZahl) GB"]
            for (label, text) in zip(werte, texte) {
                Bau.setze(text, in: label)
                // Sonst rückt mit jeder Messung alles links davon.
                gtk_label_set_width_chars(label.offen, max(gtk_label_get_width_chars(label.offen), Int32(text.count)))
            }
        }
        Bau.benenne(klappe, leitstand.spalteOffen ? wort(de: "Liste einklappen", en: "Hide list") : wort(de: "Liste ausklappen", en: "Show list"))
    }
}

enum Stil {
    static let css = """
    .tafel { background: linear-gradient(#161c28, #0d1119); border-bottom: 1px solid rgba(255,255,255,0.08); color: white; min-height: 65px; padding: 0 12px 0 14px; }
    .tafel button { color: white; }
    .nebensache, .angabe { color: #99a6bd; font-size: 12px; font-feature-settings: "tnum"; }
    .lage { font-size: 18px; font-weight: 600; padding: 4px 14px; }
    .lage.schlicht, .lage.haengt, .lage.geister { background: none; }
    .lage.haengt { color: #ff9c85; }
    .lage.knapp { color: #ffc966; }
    .vorrangname { font-size: 13px; font-weight: 600; }
    .zahl { font-size: 22px; font-weight: 600; font-feature-settings: "tnum"; }
    .symbolknopf { min-width: 32px; min-height: 32px; padding: 0; }
    .reiter { font-size: 12px; font-weight: normal; padding: 0; min-height: 15px; min-width: 0; background: none; box-shadow: none; }
    .tafel .reiter { color: #99a6bd; }
    .tafel .reiter.gewaehlt, .tafel .reiter:hover { color: white; }
    .spalte { background: #0d1119; color: white; border-left: 1px solid rgba(255,255,255,0.08); }
    .spaltenkopf { min-height: 24px; padding: 12px 14px 0 14px; }
    .spaltenkopf .symbolknopf { min-width: 24px; min-height: 24px; }
    .spaltentitel { font-size: 14px; font-weight: 600; font-feature-settings: "tnum"; }
    .massleiste { padding: 10px 14px; }
    .masse button { font-size: 13px; padding: 2px 8px; min-height: 22px; font-weight: 500; }
    .klein { font-size: 13px; font-weight: 500; padding: 2px 10px; min-height: 22px; }
    .reihe { padding: 0 8px 12px 8px; }
    .zeilenrahmen { border-radius: 10px; }
    .zeile { padding: 0; }
    .zeilenkopf { padding: 8px; border-radius: 10px; min-height: 30px; font-weight: normal; }
    .zeilenkopf:hover { background: rgba(255,255,255,0.05); }
    .name { font-size: 13px; font-weight: 600; }
    .herkunft { font-size: 11px; color: rgba(255,255,255,0.55); }
    .wert { font-size: 13px; font-weight: 500; font-feature-settings: "tnum"; }
    .zeichen { font-size: 12px; }
    .einzelheiten { padding: 0 8px 10px 46px; }
    .ordner { font-size: 12px; font-weight: normal; color: #99a6bd; padding: 0; min-height: 0; background: none; text-decoration: underline; }
    .haken { font-size: 12px; }
    popover.karte > contents { background: #293142; color: white; border-radius: 10px; padding: 11px 13px; border: 1px solid rgba(255,255,255,0.14); }
    popover.karte > arrow { background: #293142; border: 1px solid rgba(255,255,255,0.14); }
    .kartentitel { font-size: 13px; font-weight: 600; }
    .kartentext { font-size: 13px; color: rgba(255,255,255,0.88); font-feature-settings: "tnum"; }
    .kartenfuss { font-size: 12px; color: #b3bfd4; }
    """
}
