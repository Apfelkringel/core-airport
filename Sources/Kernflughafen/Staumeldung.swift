import AppKit
import Flughafen
import Observation
import UserNotifications

@MainActor @Observable
final class Staumeldung: NSObject, UNUserNotificationCenterDelegate {
    private(set) var istAn = UserDefaults.standard.bool(forKey: "meldetStau")
    @ObservationIgnored var beiAntwort: @MainActor (_ gruppe: Gruppe, _ hinten: Bool) -> Void = { _, _ in }

    nonisolated private static let nachHinten = "nachHinten", mitKnopf = "mitKnopf", gruppe = "gruppe"

    func richteEin() {
        let zentrale = UNUserNotificationCenter.current()
        zentrale.delegate = self
        let knopf = UNNotificationAction(identifier: Self.nachHinten, title: wort(de: "Nach hinten", en: "Send to Back"))
        zentrale.setNotificationCategories([UNNotificationCategory(identifier: Self.mitKnopf, actions: [knopf], intentIdentifiers: [])])
    }

    func schalte(_ an: Bool) {
        merke(an)
        guard an else { return }
        Task {
            guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) != true else { return }
            merke(false)
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        }
    }

    private func merke(_ an: Bool) {
        istAn = an
        UserDefaults.standard.set(an, forKey: "meldetStau")
    }

    func melde(_ wartende: Int, auf kerne: Int, vorn bahn: Simulation.Bahn?, istAngreifbar: Bool) {
        guard istAn else { return }
        let inhalt = UNMutableNotificationContent()
        inhalt.title = wort(de: "\(wartende) wollen auf \(kerne) Kerne", en: "\(wartende) want one of \(kerne) cores")
        if let bahn, let gruppe = bahn.gruppe, let daten = try? JSONEncoder().encode(gruppe) {
            inhalt.body = wort(de: "Am meisten rechnet: \(gruppe.titel) (\(bahn.verbrauch.alsKerne))", en: "Busiest: \(gruppe.titel) (\(bahn.verbrauch.alsKerne))")
            inhalt.userInfo = [Self.gruppe: daten]
            if istAngreifbar { inhalt.categoryIdentifier = Self.mitKnopf }
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "stau", content: inhalt, trigger: nil))
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive antwort: UNNotificationResponse) async {
        guard let daten = antwort.notification.request.content.userInfo[Self.gruppe] as? Data, let gruppe = try? JSONDecoder().decode(Gruppe.self, from: daten) else { return }
        let hinten = antwort.actionIdentifier == Self.nachHinten
        await MainActor.run { beiAntwort(gruppe, hinten) }
    }
}
