import AppKit
import Flughafen
import Observation
import UserNotifications

@MainActor @Observable
final class Meldungen: NSObject, UNUserNotificationCenterDelegate {
    private(set) var meldetStau = UserDefaults.standard.bool(forKey: "meldetStau")
    @ObservationIgnored var beiAntwort: @MainActor (Gruppe) -> Void = { _ in }
    @ObservationIgnored var beiPlatzwunsch: @MainActor () -> Void = {}
    @ObservationIgnored var beiUpdate: @MainActor () -> Void = {}

    nonisolated private static let appsZuerst = "appsZuerst", mitKnopf = "mitKnopf", gruppe = "gruppe", stau = "stau", update = "update"

    func richteEin() {
        let zentrale = UNUserNotificationCenter.current()
        zentrale.delegate = self
        let knopf = UNNotificationAction(identifier: Self.appsZuerst, title: wort(de: "Meine Apps zuerst", en: "My Apps First"))
        zentrale.setNotificationCategories([UNNotificationCategory(identifier: Self.mitKnopf, actions: [knopf], intentIdentifiers: [])])
    }

    func schalte(_ an: Bool) {
        merke(an)
        guard an else { return }
        Task {
            if await !holeErlaubnis() { merke(false) }
        }
    }

    func holeErlaubnis() async -> Bool {
        if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) == true { return true }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        return false
    }

    private func merke(_ an: Bool) {
        meldetStau = an
        UserDefaults.standard.set(an, forKey: "meldetStau")
    }

    func meldeStau(_ wartende: Int, auf kerne: Int, vorn bahn: Simulation.Bahn?) {
        guard meldetStau else { return }
        let inhalt = UNMutableNotificationContent()
        inhalt.title = wort(de: "\(wartende) wollen auf \(kerne) Kerne", en: "\(wartende) want one of \(kerne) cores")
        inhalt.categoryIdentifier = Self.mitKnopf
        if let bahn, let gruppe = bahn.gruppe, let daten = try? JSONEncoder().encode(gruppe) {
            inhalt.body = wort(de: "Am meisten rechnet: \(gruppe.titel) (\(bahn.verbrauch.alsKerne))", en: "Busiest: \(gruppe.titel) (\(bahn.verbrauch.alsKerne))")
            inhalt.userInfo = [Self.gruppe: daten]
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.stau, content: inhalt, trigger: nil))
    }

    func melde(_ fertig: Fertigwache.Fertig) {
        let inhalt = UNMutableNotificationContent()
        inhalt.title = wort(de: "Fertig: \(fertig.id.programm.titel)", en: "Done: \(fertig.id.programm.titel)")
        inhalt.body = [fertig.id.gruppe.titel, fertig.id.ort.map(Titel.von), fertig.dauer.map { wort(de: "lief \($0.alsRechenzeit)", en: "ran for \($0.alsRechenzeit)") }]
            .compactMap(\.self).joined(separator: " · ")
        if let daten = try? JSONEncoder().encode(fertig.id.gruppe) { inhalt.userInfo = [Self.gruppe: daten] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: inhalt, trigger: nil))
    }

    /// Ohne erteilte Erlaubnis bleibt es beim Knopf im Fenster. Wegen eines Updates fragt die App nicht danach.
    func melde(_ neue: Veroeffentlichung) {
        let inhalt = UNMutableNotificationContent()
        inhalt.title = wort(de: "Kernflughafen \(neue.version.description) ist da", en: "Core Airport \(neue.version.description) is here")
        inhalt.body = neue.neuigkeiten.first ?? ""
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.update, content: inhalt, trigger: nil))
    }

    /// Den Stau sieht man im offenen Fenster ohnehin. Dass etwas fertig ist, nicht unbedingt.
    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent meldung: UNNotification) async -> UNNotificationPresentationOptions {
        meldung.request.identifier == Self.stau ? [] : [.banner]
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive antwort: UNNotificationResponse) async {
        if antwort.notification.request.identifier == Self.update { return await beiUpdate() }
        if antwort.actionIdentifier == Self.appsZuerst { return await beiPlatzwunsch() }
        guard let daten = antwort.notification.request.content.userInfo[Self.gruppe] as? Data, let gruppe = try? JSONDecoder().decode(Gruppe.self, from: daten) else { return }
        await beiAntwort(gruppe)
    }
}
