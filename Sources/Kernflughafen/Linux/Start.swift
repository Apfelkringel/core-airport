import Dispatch
import Flughafen
import Foundation
import Gtk

@main
enum Start {
    @MainActor static func main() {
        // Prüfhilfe: eine Messung als Text ausgeben, um sie mit anderen Werkzeugen zu vergleichen.
        if CommandLine.arguments.contains("--stand") {
            Task {
                let messung = Messung()
                _ = await messung.messen()
                try? await Task.sleep(for: .seconds(2))
                for posten in await messung.messen()?.posten.sorted(by: { $0.kerne > $1.kerne }) ?? [] {
                    print([posten.kerne.alsKerne, posten.speicherGB.alsGB, posten.id.gruppe.titel, posten.id.programm.titel, posten.id.ort.map(Titel.von) ?? ""].joined(separator: "\t"))
                }
                exit(0)
            }
            dispatchMain()
        }
        exit(Betrieb().laufe())
    }
}

@MainActor
final class Betrieb {
    static let kennung = "local.kernflughafen"
    private let app = adw_application_new(Betrieb.kennung, GApplicationFlags(rawValue: 0))!
    private var leitstand: Leitstand?
    private var meldungen: Meldungen?
    private var fenster: Fenster?
    private var geht = false

    func laufe() -> Int32 {
        Hauptschleife.verbinde()
        bei("startup", von: app) { [unowned self] in richteEin() }
        bei("activate", von: app) { [unowned self] in zeige() }
        // Auch beim Abmelden soll niemand gebremst zurückbleiben.
        for signal in [SIGTERM, SIGINT, SIGHUP] {
            g_unix_signal_add(signal, { betrieb in
                let betrieb = Unmanaged<Betrieb>.fromOpaque(betrieb!).takeUnretainedValue()
                MainActor.assumeIsolated { betrieb.beende() }
                return 1
            }, Unmanaged.passUnretained(self).toOpaque())
        }
        return g_application_run(alsApplication, 0, nil)
    }

    private var alsApplication: UnsafeMutablePointer<GApplication> { app.roh.assumingMemoryBound(to: GApplication.self) }

    private func richteEin() {
        adw_style_manager_set_color_scheme(adw_style_manager_get_default(), ADW_COLOR_SCHEME_FORCE_DARK)
        let stil = gtk_css_provider_new()!
        gtk_css_provider_load_from_string(stil, Stil.css)
        gtk_style_context_add_provider_for_display(gdk_display_get_default(), OpaquePointer(stil), guint(GTK_STYLE_PROVIDER_PRIORITY_APPLICATION))
        gtk_window_set_default_icon_name(Self.kennung)

        let leitstand = Leitstand(), meldungen = Meldungen(alsApplication)
        (self.leitstand, self.meldungen) = (leitstand, meldungen)
        leitstand.beiStau = { [unowned leitstand] wartende, kerne in
            // Dann ist schon alles getan, was die Meldung anbietet. Und im offenen Fenster sieht man den Stau ohnehin.
            if !leitstand.appsZuerst, !leitstand.halle.istZuSehen { meldungen.meldeStau(wartende, auf: kerne, vorn: leitstand.vielrechner.first) }
        }
        leitstand.beiFertig = { meldungen.melde($0) }
        leitstand.holeErlaubnis = { true }

        handle("zeige", mit: "s") { [unowned self] angabe in
            if let angabe, let gruppe = try? JSONDecoder().decode(Gruppe.self, from: Data(angabe.utf8)) { leitstand.zeige(gruppe) }
            zeige()
        }
        handle("apps-zuerst") { _ in leitstand.appsZuerst = true }
        handle("ueber") { [unowned self] _ in zeigeUeber() }
        handle("beenden", taste: "<Control>q") { [unowned self] _ in beende() }
        handle("liste", taste: "<Control>l") { _ in leitstand.spalteOffen.toggle() }
        let stau = g_simple_action_new_stateful("bei-stau", nil, g_variant_new_boolean(meldungen.meldetStau.zahl))!
        bei("activate", von: stau) {
            meldungen.schalte(!meldungen.meldetStau)
            g_simple_action_set_state(stau, g_variant_new_boolean(meldungen.meldetStau.zahl))
        }
        g_action_map_add_action(OpaquePointer(app), stau)
        folgeFarbschema(leitstand.halle)
        Task { await leitstand.betreibe() }
    }

    private func handle(_ name: String, mit art: String? = nil, taste: String? = nil, _ tu: @escaping @MainActor (String?) -> Void) {
        let typ = art.map { g_variant_type_new($0) }
        let aktion = g_simple_action_new(name, typ ?? nil)!
        bei("activate", von: aktion, mitAngaben: { angaben in
            tu(g_value_get_variant(angaben + 1).map { String(cString: g_variant_get_string($0, nil)) })
            return false
        })
        g_action_map_add_action(OpaquePointer(app), aktion)
        if let taste {
            taste.withCString { taste in
                var tasten: [UnsafePointer<CChar>?] = [taste, nil]
                gtk_application_set_accels_for_action(app.roh.assumingMemoryBound(to: GtkApplication.self), "app." + name, &tasten)
            }
        }
    }

    /// Rahmen und Liste sind immer dunkel. Nur die Halle richtet sich danach, was im Arbeitsbereich eingestellt ist.
    private func folgeFarbschema(_ halle: HallenAnsicht) {
        let name = "org.gnome.desktop.interface", schluessel = "color-scheme"
        guard let plan = g_settings_schema_source_lookup(g_settings_schema_source_get_default(), name, 1), g_settings_schema_has_key(plan, schluessel) != 0, let einstellungen = g_settings_new(name) else { return }
        let lies: @MainActor () -> Void = {
            guard let wert = g_settings_get_string(einstellungen, schluessel) else { return }
            halle.istDunkel = String(cString: wert) == "prefer-dark"
            g_free(wert)
        }
        bei("changed::" + schluessel, von: einstellungen, lies)
        lies()
    }

    private func zeige() {
        guard let leitstand else { return }
        if fenster == nil {
            let neu = Fenster(app.roh.assumingMemoryBound(to: GtkApplication.self), leitstand)
            bei("close-request", von: neu.fenster, mitAngaben: { [unowned self] _ in
                beende()
                return true
            })
            leitstand.halle.laufe()
            fenster = neu
        }
        gtk_window_present(fenster!.fenster.als(GtkWindow.self))
    }

    /// Ohne die App könnte niemand mehr sehen, was hinten ansteht. Erst wenn alle wieder vor dürfen, ist Schluss.
    private func beende() {
        guard !geht else { return }
        geht = true
        if let fenster { gtk_widget_set_visible(fenster.fenster, 0) }
        Task {
            await leitstand?.verabschiede()
            UserDefaults.standard.sichere()
            g_application_quit(alsApplication)
        }
    }

    private func zeigeUeber() {
        let dialog = UnsafeMutableRawPointer(adw_about_dialog_new()!).assumingMemoryBound(to: GtkWidget.self)
        adw_about_dialog_set_application_name(dialog.offen, wort(de: "Kernflughafen", en: "Core Airport"))
        adw_about_dialog_set_application_icon(dialog.offen, Self.kennung)
        adw_about_dialog_set_version(dialog.offen, (try? String(contentsOfFile: Ablage.ordner + "VERSION", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines))
        adw_about_dialog_set_license_type(dialog.offen, GTK_LICENSE_MIT_X11)
        adw_about_dialog_set_comments(dialog.offen, wort(de: "Gemessen: wer rechnen will, wie viele Kerne er bekommt und wie ausgelastet jeder Kern ist.\n\nNachgestellt: wer wann an welchem Schalter steht. In Wirklichkeit wechseln Prozesse viele tausend Mal pro Sekunde.",
                                                         en: "Measured: who wants to run, how many cores they get, and how busy each core is.\n\nRe-enacted: who stands at which desk when. Real processes switch thousands of times per second."))
        adw_dialog_present(dialog.als(AdwDialog.self), fenster?.fenster)
    }
}

/// GTK wartet in seiner eigenen Hauptschleife, Swift reiht Arbeit für den Hauptthread bei Dispatch ein. Hier bekommt GTK mit, wenn dort etwas liegt.
enum Hauptschleife {
    @_silgen_name("_dispatch_get_main_queue_handle_4CF") private static func klingel() -> Int32
    @_silgen_name("_dispatch_main_queue_callback_4CF") private static func arbeiteAb(_: UnsafeMutableRawPointer?)

    static func verbinde() {
        g_unix_fd_add(klingel(), G_IO_IN, { klingel, _, _ in
            var laeuten: UInt64 = 0
            read(klingel, &laeuten, 8)
            Hauptschleife.arbeiteAb(nil)
            return 1
        }, nil)
    }
}
