import Flughafen
import Foundation
import Gtk

/// Mitteilungen des Arbeitsbereichs. Er zeigt sie nur, wenn die App mit ihrer Startdatei eingerichtet ist.
@MainActor
final class Meldungen {
    private let app: UnsafeMutablePointer<GApplication>
    private(set) var meldetStau = UserDefaults.standard.bool(forKey: "meldetStau")

    init(_ app: UnsafeMutablePointer<GApplication>) { self.app = app }

    func schalte(_ an: Bool) {
        meldetStau = an
        UserDefaults.standard.set(an, forKey: "meldetStau")
    }

    func meldeStau(_ wartende: Int, auf kerne: Int, vorn bahn: Simulation.Bahn?) {
        guard meldetStau else { return }
        let gruppe = bahn?.gruppe
        let text = bahn.flatMap { bahn in gruppe.map { wort(de: "Am meisten rechnet: \($0.titel) (\(bahn.verbrauch.alsKerne))", en: "Busiest: \($0.titel) (\(bahn.verbrauch.alsKerne))") } }
        sende("stau", wort(de: "\(wartende) wollen auf \(kerne) Kerne", en: "\(wartende) want one of \(kerne) cores"), text ?? "", zu: gruppe, knopf: (wort(de: "Meine Apps zuerst", en: "My Apps First"), "app.apps-zuerst"))
    }

    func melde(_ fertig: Fertigwache.Fertig) {
        let text = [fertig.id.gruppe.titel, fertig.id.ort.map(Titel.von), fertig.dauer.map { wort(de: "lief \($0.alsRechenzeit)", en: "ran for \($0.alsRechenzeit)") }].compactMap(\.self).joined(separator: " · ")
        sende(UUID().uuidString, wort(de: "Fertig: \(fertig.id.programm.titel)", en: "Done: \(fertig.id.programm.titel)"), text, zu: fertig.id.gruppe)
    }

    /// Ein Klick auf die Mitteilung zeigt die Gruppe im Fenster.
    private func sende(_ kennung: String, _ titel: String, _ text: String, zu gruppe: Gruppe?, knopf: (name: String, aktion: String)? = nil) {
        let meldung = g_notification_new(titel)!
        defer { g_object_unref(meldung.roh) }
        g_notification_set_body(meldung, text)
        if let gruppe, let daten = try? JSONEncoder().encode(gruppe) { g_notification_set_default_action_and_target_value(meldung, "app.zeige", g_variant_new_string(String(decoding: daten, as: UTF8.self))) }
        if let knopf { g_notification_add_button(meldung, knopf.name, knopf.aktion) }
        g_application_send_notification(app, kennung, meldung)
    }
}
