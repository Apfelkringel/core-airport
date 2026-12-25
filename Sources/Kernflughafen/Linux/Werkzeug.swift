import Foundation
import Gtk
import Observation

typealias Widget = UnsafeMutablePointer<GtkWidget>

extension UnsafeMutablePointer where Pointee == GtkWidget {
    /// Manche Typen von GTK haben in Swift einen eigenen Zeiger, manche keinen.
    var offen: OpaquePointer { OpaquePointer(self) }
    func als<Typ>(_: Typ.Type) -> UnsafeMutablePointer<Typ> { UnsafeMutableRawPointer(self).assumingMemoryBound(to: Typ.self) }

    func klassen(_ namen: String...) -> Widget {
        namen.forEach { gtk_widget_add_css_class(self, $0) }
        return self
    }

    /// Ändert sich nichts, soll GTK auch nichts neu berechnen.
    func zeige(_ an: Bool) { if gtk_widget_get_visible(self) != an.zahl { gtk_widget_set_visible(self, an.zahl) } }
}

extension Bool { var zahl: gboolean { self ? 1 : 0 } }

private final class Kasten: Sendable {
    let tu: @MainActor (UnsafePointer<GValue>) -> Bool
    init(_ tu: @escaping @MainActor (UnsafePointer<GValue>) -> Bool) { self.tu = tu }
}

/// Ruft `tu` bei jedem Signal, egal welche Angaben es mitbringt.
/// - Parameter tu: Bekommt die Angaben des Signals, zuerst den Absender. Was es zurückgibt, zählt nur bei Signalen, die danach fragen.
@MainActor
func bei(_ signal: String, von ding: some Zeiger, mitAngaben tu: @escaping @MainActor (UnsafePointer<GValue>) -> Bool) {
    let abschluss = g_closure_new_simple(guint(MemoryLayout<GClosure>.size), Unmanaged.passRetained(Kasten(tu)).toOpaque())!
    g_closure_add_finalize_notifier(abschluss, abschluss.pointee.data) { daten, _ in Unmanaged<Kasten>.fromOpaque(daten!).release() }
    g_closure_set_marshal(abschluss) { abschluss, ergebnis, _, angaben, _, _ in
        let kasten = Unmanaged<Kasten>.fromOpaque(abschluss!.pointee.data).takeUnretainedValue()
        nonisolated(unsafe) let angaben = angaben!
        // GTK meldet sich nur aus der Hauptschleife.
        let antwort = MainActor.assumeIsolated { kasten.tu(angaben) }
        if let ergebnis, ergebnis.pointee.g_type == GType(5 << 2) { g_value_set_boolean(ergebnis, antwort.zahl) }
    }
    g_signal_connect_closure(ding.roh, signal, abschluss, 0)
}

@MainActor
func bei(_ signal: String, von ding: some Zeiger, _ tu: @escaping @MainActor () -> Void) {
    bei(signal, von: ding) { _ in
        tu()
        return false
    }
}

protocol Zeiger { var roh: UnsafeMutableRawPointer { get } }
extension UnsafeMutablePointer: Zeiger { var roh: UnsafeMutableRawPointer { UnsafeMutableRawPointer(self) } }
extension OpaquePointer: Zeiger { var roh: UnsafeMutableRawPointer { UnsafeMutableRawPointer(self) } }

/// Führt `tu` sofort aus und wieder, sobald sich etwas ändert, das es dabei gelesen hat.
@MainActor
func beobachte(_ tu: @escaping @MainActor () -> Void) {
    withObservationTracking(tu) { Task { @MainActor in beobachte(tu) } }
}

@MainActor
enum Bau {
    static func zeile(abstand: Int32 = 0, _ kinder: Widget...) -> Widget { kasten(GTK_ORIENTATION_HORIZONTAL, abstand, kinder) }
    static func saeule(abstand: Int32 = 0, _ kinder: Widget...) -> Widget { kasten(GTK_ORIENTATION_VERTICAL, abstand, kinder) }

    private static func kasten(_ richtung: GtkOrientation, _ abstand: Int32, _ kinder: [Widget]) -> Widget {
        let kasten = gtk_box_new(richtung, abstand)!
        kinder.forEach { fuege($0, in: kasten) }
        return kasten
    }

    static func fuege(_ kind: Widget, in kasten: Widget) { gtk_box_append(kasten.als(GtkBox.self), kind) }

    static func text(_ text: String = "", _ klassen: String...) -> Widget {
        let neu = gtk_label_new(text)!
        gtk_label_set_xalign(neu.offen, 0)
        klassen.forEach { gtk_widget_add_css_class(neu, $0) }
        return neu
    }

    static func knopf(_ text: String, _ klassen: String..., tu: @escaping @MainActor () -> Void) -> Widget {
        let neu = gtk_button_new_with_label(text)!
        gtk_widget_set_valign(neu, GTK_ALIGN_CENTER)
        klassen.forEach { gtk_widget_add_css_class(neu, $0) }
        bei("clicked", von: neu, tu)
        return neu
    }

    static func symbolknopf(_ symbol: String, _ name: String, tu: @escaping @MainActor () -> Void) -> Widget {
        let neu = gtk_button_new_from_icon_name(symbol)!.klassen("flat", "circular", "symbolknopf")
        gtk_widget_set_valign(neu, GTK_ALIGN_CENTER)
        benenne(neu, name)
        bei("clicked", von: neu, tu)
        return neu
    }

    /// Zeigt den Namen beim Drüberfahren und sagt ihn auch dem Bildschirmleser.
    static func benenne(_ widget: Widget, _ name: String) {
        if gtk_widget_get_tooltip_text(widget).map({ String(cString: $0) }) != name { gtk_widget_set_tooltip_text(widget, name) }
    }

    static func setze(_ text: String, in label: Widget) {
        if String(cString: gtk_label_get_text(label.offen)) != text { gtk_label_set_text(label.offen, text) }
    }

    static func setze(_ text: String, auf knopf: Widget) {
        if gtk_button_get_label(knopf.als(GtkButton.self)).map({ String(cString: $0) }) != text { gtk_button_set_label(knopf.als(GtkButton.self), text) }
    }

    /// Meldet nur, was der Mensch umstellt, nicht was die App selbst setzt.
    static func haken(_ text: String, tu: @escaping @MainActor (Bool) -> Void) -> Widget {
        let neu = gtk_check_button_new_with_label(text)!.klassen("haken")
        bei("toggled", von: neu) { if !stelltSelbst { tu(gtk_check_button_get_active(neu.als(GtkCheckButton.self)) != 0) } }
        return neu
    }

    static func stelle(_ haken: Widget, _ an: Bool) {
        stelltSelbst = true
        gtk_check_button_set_active(haken.als(GtkCheckButton.self), an.zahl)
        stelltSelbst = false
    }

    private static var stelltSelbst = false
}

/// Ein Widget, das die App selbst bemalt.
@MainActor
final class Flaeche {
    let widget: Widget
    fileprivate let male: (Leinwand, CGSize) -> Void

    init(_ male: @escaping (Leinwand, CGSize) -> Void) {
        self.male = male
        widget = UnsafeMutableRawPointer(g_object_new_with_properties(Self.typ, 0, nil, nil)!).assumingMemoryBound(to: GtkWidget.self)
        g_object_set_data_full(widget.als(GObject.self), Self.schluessel, Unmanaged.passRetained(self).toOpaque()) { Unmanaged<Flaeche>.fromOpaque($0!).release() }
    }

    func maleNeu() { gtk_widget_queue_draw(widget) }

    nonisolated private static let schluessel = "flaeche"

    /// GTK kennt nur eigene Klassen. Diese hier reicht das Malen an Swift weiter.
    private static let typ = g_type_register_static_simple(gtk_widget_get_type(), "KernflughafenFlaeche", guint(MemoryLayout<GtkWidgetClass>.size), { klasse, _ in
        klasse!.assumingMemoryBound(to: GtkWidgetClass.self).pointee.snapshot = { widget, aufnahme in
            guard let widget, let aufnahme, let daten = g_object_get_data(widget.als(GObject.self), Flaeche.schluessel) else { return }
            let groesse = CGSize(width: Double(gtk_widget_get_width(widget)), height: Double(gtk_widget_get_height(widget)))
            let flaeche = Unmanaged<Flaeche>.fromOpaque(daten).takeUnretainedValue()
            nonisolated(unsafe) let leinwand = aufnahme
            MainActor.assumeIsolated { flaeche.male(Leinwand(aufnahme: leinwand), groesse) }
        }
    }, guint(MemoryLayout<GtkWidget>.size), nil, GTypeFlags(rawValue: 0))
}
