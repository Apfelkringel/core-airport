import Flughafen
import Foundation
import Gtk

/// Zeigt die Erklärung zu dem, worauf der Zeiger liegt. Es gibt nur eine Karte, sie wandert mit.
@MainActor
final class Karten {
    private let zeiger: Kartenzeiger
    private let blase = gtk_popover_new()!.klassen("karte")
    private let titel = Bau.text("", "kartentitel"), text = Bau.text("", "kartentext"), nebenbei = Bau.text("", "kartenfuss")
    private var ziele: [AnyHashable: Ziel] = [:]

    private struct Ziel {
        let widget: Widget
        let rahmen: () -> CGRect?
        let erklaerung: () -> Erklaerung?
    }

    /// Wer sonst ein Ziel sein kann, ohne selbst ein Widget zu haben.
    var gegenstand: (AnyHashable) -> (widget: Widget, rahmen: CGRect, erklaerung: Erklaerung)? = { _ in nil }

    init(_ zeiger: Kartenzeiger, in fenster: Widget) {
        self.zeiger = zeiger
        for zeile in [titel, text, nebenbei] {
            gtk_label_set_wrap(zeile.offen, 1)
            gtk_label_set_max_width_chars(zeile.offen, 40)
        }
        gtk_popover_set_child(blase.als(GtkPopover.self), Bau.saeule(abstand: 5, titel, text, nebenbei))
        gtk_popover_set_autohide(blase.als(GtkPopover.self), 0)
        gtk_widget_set_can_target(blase, 0)
        gtk_widget_set_can_focus(blase, 0)
        gtk_widget_set_parent(blase, fenster)
        beobachte { [unowned self] in zeige(zeiger.offen) }
    }

    /// - Parameter rahmen: Worauf die Karte zeigt, in diesem Widget. Ohne Angabe auf das ganze.
    func erklaere(_ widget: Widget, an rahmen: @escaping () -> CGRect? = { nil }, _ erklaerung: @escaping () -> Erklaerung?) {
        let ich = AnyHashable(widget)
        ziele[ich] = Ziel(widget: widget, rahmen: rahmen, erklaerung: erklaerung)
        let maus = gtk_event_controller_motion_new()!
        bei("enter", von: maus) { [zeiger] in zeiger.betritt(ich) }
        bei("leave", von: maus) { [zeiger] in zeiger.verlaesst(ich) }
        gtk_widget_add_controller(widget, maus)
    }

    func vergiss(_ widget: Widget) {
        zeiger.verlaesst(widget)
        ziele[widget] = nil
    }

    private func zeige(_ offen: AnyHashable?) {
        guard let offen, let (widget, rahmen, erklaerung) = ziel(offen), let fenster = gtk_widget_get_parent(blase) else { return gtk_popover_popdown(blase.als(GtkPopover.self)) }
        var ecke = graphene_point_t(), ursprung = rahmen.origin.graphene
        guard gtk_widget_compute_point(widget, fenster, &ursprung, &ecke) != 0 else { return }
        Bau.setze(erklaerung.titel, in: titel)
        Bau.setze(erklaerung.text, in: text)
        Bau.setze(erklaerung.nebenbei ?? "", in: nebenbei)
        nebenbei.zeige(erklaerung.nebenbei != nil)
        var stelle = GdkRectangle(x: Int32(ecke.x), y: Int32(ecke.y), width: Int32(rahmen.width.rounded(.up)), height: Int32(rahmen.height.rounded(.up)))
        gtk_popover_set_pointing_to(blase.als(GtkPopover.self), &stelle)
        gtk_popover_set_position(blase.als(GtkPopover.self), erklaerung.liegtDarueber ? GTK_POS_TOP : GTK_POS_BOTTOM)
        gtk_popover_popup(blase.als(GtkPopover.self))
    }

    private func ziel(_ offen: AnyHashable) -> (Widget, CGRect, Erklaerung)? {
        guard let ziel = ziele[offen] else { return gegenstand(offen).map { ($0.widget, $0.rahmen, $0.erklaerung) } }
        guard let erklaerung = ziel.erklaerung() else { return nil }
        let ganz = CGRect(x: 0, y: 0, width: Double(gtk_widget_get_width(ziel.widget)), height: Double(gtk_widget_get_height(ziel.widget)))
        return (ziel.widget, ziel.rahmen() ?? ganz, erklaerung)
    }
}
