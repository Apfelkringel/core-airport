import AppKit
import Flughafen
import Observation

/// Sucht auf GitHub nach einer neueren Fassung und baut sie auf Wunsch ein. Von selbst installiert sie nichts.
@MainActor @Observable
final class Aktualisierung {
    private(set) var neue: Veroeffentlichung?
    private(set) var fortschritt: Progress?
    private(set) var fehler: String?
    /// Das Fensterchen mit den Neuigkeiten.
    var istOffen = false
    var suchtSelbst = UserDefaults.standard.object(forKey: "suchtUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(suchtSelbst, forKey: "suchtUpdates")
            if suchtSelbst { Task { try? await suche() } }
        }
    }
    @ObservationIgnored var beiNeuer: (Veroeffentlichung) -> Void = { _ in }

    let hier = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(Version.init)
    private static let quelle = URL(string: "https://api.github.com/repos/Apfelkringel/core-airport/releases/latest")!

    func betreibe() async {
        while !Task.isCancelled {
            if suchtSelbst { try? await suche() }
            try? await Task.sleep(for: .seconds(6 * 3600))
        }
    }

    private func suche() async throws {
        guard let hier, fortschritt == nil else { return }
        var anfrage = URLRequest(url: Self.quelle)
        // Sonst stünden hier die Versionen von App und macOS und die Sprachen des Nutzers.
        anfrage.setValue("CoreAirport", forHTTPHeaderField: "User-Agent")
        anfrage.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (daten, antwort) = try await URLSession(configuration: .ephemeral).data(for: anfrage)
        guard (antwort as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let gefunden = try Veroeffentlichung(github: daten)
        guard fortschritt == nil else { return }
        neue = gefunden.version > hier ? gefunden : nil
        guard let neue, UserDefaults.standard.string(forKey: "gemeldetesUpdate") != neue.version.description else { return }
        UserDefaults.standard.set(neue.version.description, forKey: "gemeldetesUpdate")
        beiNeuer(neue)
    }

    /// - Returns: Ob es etwas Neues gibt. Wenn nicht, sagt ein Hinweis das selbst.
    func sucheAufWunsch() async -> Bool {
        let hinweis = NSAlert()
        do {
            try await suche()
            if neue != nil { return true }
            hinweis.messageText = wort(de: "Du hast die neueste Version", en: "You have the latest version")
            hinweis.informativeText = hier.map { "\($0)" } ?? ""
        } catch {
            hinweis.messageText = wort(de: "GitHub antwortet nicht", en: "GitHub is not responding")
            hinweis.informativeText = wort(de: "Versuch es später noch einmal.", en: "Try again later.")
        }
        NSApplication.shared.activate()
        hinweis.runModal()
        return false
    }

    func installiere() async {
        guard let neue, fortschritt == nil else { return }
        fehler = nil
        fortschritt = Progress()
        let app = Bundle.main.bundleURL
        do {
            try await Einbau.ersetze(app, durch: neue) { begonnen in Task { @MainActor in self.fortschritt = begonnen } }
            try Einbau.oeffneNachEnde(app)
            // Direkt aus einer Task heraus wartet das Beenden für immer auf sich selbst.
            RunLoop.main.perform { MainActor.assumeIsolated { NSApplication.shared.terminate(nil) } }
        } catch {
            fehler = (error as? Einbau.Fehler)?.text ?? wort(de: "Der Download hat nicht geklappt.", en: "The download failed.")
            fortschritt = nil
        }
    }
}
