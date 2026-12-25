import Foundation
import Gtk

typealias Farbe = GdkRGBA

extension Farben {
    static func hex(_ wert: UInt32) -> Farbe { Farbe(red: Float(wert >> 16 & 0xFF) / 255, green: Float(wert >> 8 & 0xFF) / 255, blue: Float(wert & 0xFF) / 255, alpha: 1) }
    static let weiss = hex(0xFFFFFF)
}

extension Farbe {
    func deckend(_ alpha: Double) -> Farbe { Farbe(red: red, green: green, blue: blue, alpha: Float(alpha)) }
}

extension CGPoint { var graphene: graphene_point_t { graphene_point_t(x: Float(x), y: Float(y)) } }
extension CGRect {
    var graphene: graphene_rect_t { graphene_rect_t(origin: origin.graphene, size: graphene_size_t(width: Float(width), height: Float(height))) }
}

/// Ein Bild auf der Grafikkarte.
final class Textur {
    let zeiger: OpaquePointer
    var breite: Int { Int(gdk_texture_get_width(zeiger)) }
    var hoehe: Int { Int(gdk_texture_get_height(zeiger)) }

    /// Übernimmt die Verantwortung für den Zeiger.
    init(_ zeiger: OpaquePointer) { self.zeiger = zeiger }
    deinit { g_object_unref(zeiger.roh) }
}

/// Etwas Gemaltes, das sich ohne neues Rechnen wieder zeigen lässt.
final class Aufnahmebild {
    fileprivate let knoten: OpaquePointer?

    @MainActor init(_ male: (Leinwand) -> Void) {
        let leinwand = Leinwand(aufnahme: gtk_snapshot_new())
        male(leinwand)
        knoten = gtk_snapshot_free_to_node(leinwand.aufnahme)
    }

    deinit { if let knoten { gsk_render_node_unref(knoten) } }

    /// Für Bilder, die oft klein und gedreht erscheinen. Ein Punkt wird zu `schaerfe` Bildpunkten.
    @MainActor func textur(_ groesse: CGSize, schaerfe: Double) -> Textur {
        let grosses = Aufnahmebild { leinwand in leinwand.an(.zero, x: schaerfe, y: schaerfe) { leinwand.zeige(self) } }
        var rahmen = CGRect(x: 0, y: 0, width: (groesse.width * schaerfe).rounded(), height: (groesse.height * schaerfe).rounded()).graphene
        guard let knoten = grosses.knoten else { return Pixel(breite: 1, hoehe: 1).textur }
        return Textur(gsk_renderer_render_texture(Self.maler, knoten, &rahmen))
    }

    @MainActor private static let maler: OpaquePointer = {
        let maler = gsk_cairo_renderer_new()!
        gsk_renderer_realize_for_display(maler, gdk_display_get_default(), nil)
        return maler
    }()
}

/// Malt in Punkten, Ursprung oben links.
@MainActor
struct Leinwand {
    let aufnahme: OpaquePointer

    func zeige(_ bild: Aufnahmebild) { if let knoten = bild.knoten { gtk_snapshot_append_node(aufnahme, knoten) } }

    func zeige(_ textur: Textur, in rahmen: CGRect) {
        var rahmen = rahmen.graphene
        // Verkleinert auch so weich. `gtk_snapshot_append_scaled_texture` rechnet dafür jedes Mal ein Zwischenbild.
        gtk_snapshot_append_texture(aufnahme, textur.zeiger, &rahmen)
    }

    func flaeche(_ rahmen: CGRect, _ farbe: Farbe) {
        var (rahmen, farbe) = (rahmen.graphene, farbe)
        gtk_snapshot_append_color(aufnahme, &farbe, &rahmen)
    }

    func flaeche(_ ecken: [CGPoint], _ farbe: Farbe) {
        let weg = gsk_path_builder_new()
        for (nummer, ecke) in ecken.enumerated() {
            if nummer == 0 { gsk_path_builder_move_to(weg, Float(ecke.x), Float(ecke.y)) } else { gsk_path_builder_line_to(weg, Float(ecke.x), Float(ecke.y)) }
        }
        gsk_path_builder_close(weg)
        let fertig = gsk_path_builder_free_to_path(weg)
        defer { gsk_path_unref(fertig) }
        var farbe = farbe
        gtk_snapshot_append_fill(aufnahme, fertig, GSK_FILL_RULE_WINDING, &farbe)
    }

    func verlauf(_ rahmen: CGRect, von: Farbe, bis: Farbe, senkrecht: Bool = false) {
        var stufen = [GskColorStop(offset: 0, color: von), GskColorStop(offset: 1, color: bis)], flaeche = rahmen.graphene
        var beginn = rahmen.origin.graphene, ende = CGPoint(x: senkrecht ? rahmen.minX : rahmen.maxX, y: senkrecht ? rahmen.maxY : rahmen.minY).graphene
        gtk_snapshot_append_linear_gradient(aufnahme, &flaeche, &beginn, &ende, &stufen, 2)
    }

    func ausschnitt(_ rahmen: CGRect, ecken: Double = 0, _ male: () -> Void) {
        var flaeche = rahmen.graphene
        if ecken > 0 {
            var rund = GskRoundedRect()
            gsk_rounded_rect_init_from_rect(&rund, &flaeche, Float(ecken))
            gtk_snapshot_push_rounded_clip(aufnahme, &rund)
        } else {
            gtk_snapshot_push_clip(aufnahme, &flaeche)
        }
        male()
        gtk_snapshot_pop(aufnahme)
    }

    func deckend(_ deckkraft: Double, _ male: () -> Void) {
        guard deckkraft > 0 else { return }
        guard deckkraft < 1 else { return male() }
        gtk_snapshot_push_opacity(aufnahme, deckkraft)
        male()
        gtk_snapshot_pop(aufnahme)
    }

    func an(_ ort: CGPoint, x: Double = 1, y: Double = 1, winkel: Double = 0, _ male: () -> Void) {
        gtk_snapshot_save(aufnahme)
        var ziel = ort.graphene
        gtk_snapshot_translate(aufnahme, &ziel)
        if winkel != 0 { gtk_snapshot_rotate(aufnahme, Float(winkel * 180 / .pi)) }
        if x != 1 || y != 1 { gtk_snapshot_scale(aufnahme, Float(x), Float(y)) }
        male()
        gtk_snapshot_restore(aufnahme)
    }

    /// Mischt eine Farbe in alles, was `male` zeigt, ohne die Ränder zu füllen.
    func getoent(_ ton: Farbe, _ anteil: Double, _ male: () -> Void) {
        guard anteil > 0 else { return male() }
        let rest = Float(1 - anteil), teil = Float(anteil)
        var faktoren = graphene_matrix_t(), zusatz = graphene_vec4_t()
        graphene_matrix_init_scale(&faktoren, rest, rest, rest)
        graphene_vec4_init(&zusatz, ton.red * teil, ton.green * teil, ton.blue * teil, 0)
        gtk_snapshot_push_color_matrix(aufnahme, &faktoren, &zusatz)
        male()
        gtk_snapshot_pop(aufnahme)
    }

    func mitSchatten(_ farbe: Farbe, versatz: Double, weich: Double, _ male: () -> Void) {
        var schatten = GskShadow(color: farbe, dx: 0, dy: Float(versatz), radius: Float(weich))
        gtk_snapshot_push_shadow(aufnahme, &schatten, 1)
        male()
        gtk_snapshot_pop(aufnahme)
    }

    func zeige(_ schrift: Schrift, bei ort: CGPoint, _ farbe: Farbe) {
        an(ort) {
            var farbe = farbe
            gtk_snapshot_append_layout(aufnahme, schrift.satz, &farbe)
        }
    }

    /// Ein Symbol des Systems, mittig in `rahmen` und in einer Farbe.
    func symbol(_ name: String, in rahmen: CGRect, _ farbe: Farbe) {
        guard let symbol = gtk_icon_theme_lookup_icon(gtk_icon_theme_get_for_display(gdk_display_get_default()), name + "-symbolic", nil, Int32(rahmen.width.rounded(.up)), 4,
                                                      GTK_TEXT_DIR_NONE, GTK_ICON_LOOKUP_FORCE_SYMBOLIC) else { return }
        defer { g_object_unref(symbol.roh) }
        an(rahmen.origin) {
            let farben = [farbe, farbe, farbe, farbe]
            gtk_symbolic_paintable_snapshot_symbolic(symbol, aufnahme, rahmen.width, rahmen.height, farben, 4)
        }
    }
}

/// Gesetzter Text in der Schrift des Systems. Ziffern sind gleich breit, damit wechselnde Zahlen nicht wackeln.
@MainActor
final class Schrift {
    fileprivate let satz: OpaquePointer
    private let stil = pango_font_description_new()!

    enum Dicke {
        case halbfett, fett, schwer
        fileprivate var wert: PangoWeight { switch self { case .halbfett: PANGO_WEIGHT_SEMIBOLD; case .fett: PANGO_WEIGHT_BOLD; case .schwer: PANGO_WEIGHT_HEAVY } }
    }

    init(_ text: String, _ groesse: Double, _ dicke: Dicke) {
        satz = pango_layout_new(Self.kontext)
        pango_font_description_set_weight(stil, dicke.wert)
        let ziffern = pango_attr_list_new()
        pango_attr_list_insert(ziffern, pango_attr_font_features_new("tnum=1"))
        pango_layout_set_attributes(satz, ziffern)
        pango_attr_list_unref(ziffern)
        stelle(groesse)
        pango_layout_set_text(satz, text, -1)
    }

    isolated deinit {
        pango_font_description_free(stil)
        g_object_unref(satz.roh)
    }

    func stelle(_ groesse: Double) {
        pango_font_description_set_absolute_size(stil, groesse * Double(PANGO_SCALE))
        pango_layout_set_font_description(satz, stil)
    }

    /// Bricht zwischen Wörtern um oder kürzt mit „…“.
    func passeEin(_ breite: Double, zeilen: Int = 1) {
        pango_layout_set_width(satz, Int32(breite * Double(PANGO_SCALE)))
        pango_layout_set_wrap(satz, PANGO_WRAP_WORD_CHAR)
        pango_layout_set_height(satz, Int32(-zeilen))
        pango_layout_set_ellipsize(satz, PANGO_ELLIPSIZE_END)
    }

    var groesse: CGSize {
        var breite: Int32 = 0, hoehe: Int32 = 0
        pango_layout_get_size(satz, &breite, &hoehe)
        return CGSize(width: Double(breite) / Double(PANGO_SCALE), height: Double(hoehe) / Double(PANGO_SCALE))
    }

    private static let kontext: OpaquePointer = {
        let kontext = pango_font_map_create_context(pango_cairo_font_map_get_default())!
        // Die Halle skaliert Texte beim Zeichnen. Auf ganze Punkte gerundet stünden die Buchstaben dann ungleich weit auseinander.
        pango_context_set_round_glyph_positions(kontext, 0)
        var wert = GValue()
        g_object_get_property(UnsafeMutableRawPointer(gtk_settings_get_default()!).assumingMemoryBound(to: GObject.self), "gtk-font-name", &wert)
        if let name = g_value_get_string(&wert), let stil = pango_font_description_from_string(name) {
            pango_context_set_font_description(kontext, stil)
            pango_font_description_free(stil)
        }
        g_value_unset(&wert)
        return kontext
    }()
}
