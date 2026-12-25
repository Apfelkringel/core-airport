import Flughafen
import Foundation
import Gtk

@MainActor
final class Verlaufsbild {
    let widget: Widget
    private let leitstand: Leitstand
    private let beschriftung = Bau.text("", "nebensache")
    private let reiter = gtk_stack_new()!
    private var knoepfe: [Widget] = []
    private lazy var kurve = Flaeche { [unowned self] in male($0, $1) }
    private static let hoehe = 30.0

    private var blick: Verlaufsblick { Verlaufsblick(leitstand: leitstand, groesse: CGSize(width: Double(gtk_widget_get_width(kurve.widget)), height: Self.hoehe)) }

    init(_ leitstand: Leitstand, _ karten: Karten) {
        self.leitstand = leitstand
        widget = Bau.saeule(abstand: 3)
        gtk_widget_set_valign(widget, GTK_ALIGN_CENTER)
        knoepfe = [(wort(de: "10 Minuten", en: "10 minutes"), false), (wort(de: "24 Stunden", en: "24 hours"), true)].map { name, tag in
            let knopf = Bau.knopf(name, "flat", "reiter") { leitstand.zeigtTag = tag }
            // Unter der Kurve, sonst verdeckte die Karte, was sie erklärt.
            karten.erklaere(knopf, an: { CGRect(x: 0, y: 0, width: 60, height: 20 + Self.hoehe) }) { .verlauf(tag: tag) }
            return knopf
        }
        let auswahl = Bau.zeile(abstand: 12)
        knoepfe.forEach { Bau.fuege($0, in: auswahl) }
        gtk_stack_add_named(reiter.offen, auswahl, "auswahl")
        gtk_label_set_ellipsize(beschriftung.offen, PANGO_ELLIPSIZE_END)
        gtk_stack_add_named(reiter.offen, beschriftung, "beschriftung")
        gtk_widget_set_size_request(reiter, -1, 16)
        Bau.fuege(reiter, in: widget)

        gtk_widget_set_size_request(kurve.widget, 150, Int32(Self.hoehe))
        Bau.fuege(kurve.widget, in: widget)
        sage_bildschirmleser(kurve.widget, GTK_ACCESSIBLE_PROPERTY_LABEL, wort(de: "Wer zuletzt anstand", en: "Who queued recently"))

        let maus = gtk_event_controller_motion_new()!, klick = gtk_gesture_click_new()!
        bei("motion", von: maus, mitAngaben: { [unowned self] in zeige(auf: g_value_get_double($0 + 1)) })
        bei("leave", von: maus) { leitstand.zeigerAufVerlauf = nil }
        bei("released", von: klick, mitAngaben: { [unowned self] in
            _ = zeige(auf: g_value_get_double($0 + 2))
            blick.waehle()
            return false
        })
        gtk_widget_add_controller(kurve.widget, maus)
        gtk_widget_add_controller(kurve.widget, klick)
        beobachte { [unowned self] in richteDich() }
    }

    private func zeige(auf x: Double) -> Bool {
        leitstand.zeigerAufVerlauf = x
        gtk_widget_set_cursor_from_name(kurve.widget, blick.waehlbar == nil ? nil : "pointer")
        return false
    }

    private func richteDich() {
        let text = blick.beschriftung
        if let text { Bau.setze(gtk_widget_get_width(kurve.widget) > 200 ? text.lang : text.kurz, in: beschriftung) }
        gtk_stack_set_visible_child_name(reiter.offen, text == nil ? "auswahl" : "beschriftung")
        for (knopf, tag) in zip(knoepfe, [false, true]) { if leitstand.zeigtTag == tag { gtk_widget_add_css_class(knopf, "gewaehlt") } else { gtk_widget_remove_css_class(knopf, "gewaehlt") } }
        _ = (leitstand.stand == nil, leitstand.rueckblick?.beginn)
        kurve.maleNeu()
    }

    private func male(_ leinwand: Leinwand, _ groesse: CGSize) {
        let blick = blick, ganz = CGRect(origin: .zero, size: groesse)
        leinwand.ausschnitt(ganz, ecken: 6) {
            leinwand.flaeche(ganz, Farben.weiss.deckend(0.05))
            if leitstand.zeigtTag {
                for (rahmen, ton) in blick.saeulen {
                    let farbe = switch ton {
                    case .genug: Farben.bahnen[1]
                    case .zuViel: Farben.bahnen[5]
                    case .gezeigt: Farben.weiss
                    }
                    leinwand.flaeche(rahmen, farbe)
                }
            } else {
                for (bahn, ecken) in blick.flaechen { leinwand.flaeche(ecken, Farben.bahnen[bahn]) }
                if let x = blick.strich { leinwand.flaeche(CGRect(x: x - 0.5, y: 0, width: 1, height: groesse.height), Farben.weiss) }
            }
        }
    }
}
