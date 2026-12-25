import CryptoKit
import Flughafen
import Foundation
import Security

/// Ersetzt die laufende App durch eine neuere. Erst wenn alles geprüft ist, wird getauscht, und das in einem Schritt.
enum Einbau {
    enum Fehler: Error {
        case beschaedigt, passtNicht, altesSystem(String), keinPlatzrecht

        var text: String {
            switch self {
            case .beschaedigt: wort(de: "Der Download ist beschädigt. Es wurde nichts verändert.", en: "The download is damaged. Nothing was changed.")
            case .passtNicht: wort(de: "Im Download steckt nicht die erwartete App. Es wurde nichts verändert.", en: "The download does not contain the expected app. Nothing was changed.")
            case .altesSystem(let version): wort(de: "Das Update braucht macOS \(version).", en: "The update needs macOS \(version).")
            case .keinPlatzrecht: wort(de: "Die App darf sich hier nicht ersetzen. Lege sie in den Ordner „Programme“ und öffne sie von dort.",
                                       en: "The app can't replace itself here. Move it to the Applications folder and open it from there.")
            }
        }
    }

    /// - Parameter melde: bekommt den Fortschritt, sobald der Download beginnt.
    static func ersetze(_ app: URL, durch neue: Veroeffentlichung, melde: @escaping @Sendable (Progress) -> Void) async throws {
        // Frisch geladene Apps startet macOS aus einem schreibgeschützten Ersatzordner.
        guard !app.path.contains("/AppTranslocation/"), FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else { throw Fehler.keinPlatzrecht }
        var anfrage = URLRequest(url: neue.paket)
        anfrage.setValue("CoreAirport", forHTTPHeaderField: "User-Agent")
        anfrage.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (geladen, antwort) = try await URLSession(configuration: .ephemeral).download(for: anfrage, delegate: Beobachter(melde: melde))
        defer { try? FileManager.default.removeItem(at: geladen) }
        if let antwort = antwort as? HTTPURLResponse, antwort.statusCode != 200 { throw URLError(.badServerResponse) }
        let summe = SHA256.hash(data: try Data(contentsOf: geladen, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard summe == neue.pruefsumme else { throw Fehler.beschaedigt }

        let ordner = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        try packeAus(geladen, nach: ordner)
        let frische = try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil).filter { $0.pathExtension == "app" }
        guard frische.count == 1, let frisch = frische.first else { throw Fehler.passtNicht }
        try pruefe(frisch, gegen: app, neue.version)
        do {
            _ = try FileManager.default.replaceItemAt(app, withItemAt: frisch, options: .usingNewMetadataOnly)
        } catch {
            throw Fehler.keinPlatzrecht
        }
    }

    private static func packeAus(_ paket: URL, nach ordner: URL) throws {
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", paket.path, ordner.path]
        ditto.standardError = FileHandle.nullDevice
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw Fehler.beschaedigt }
    }

    private static func pruefe(_ frisch: URL, gegen app: URL, _ version: Version) throws {
        func angabe(_ schluessel: String, _ bundle: URL) -> String? {
            NSDictionary(contentsOf: bundle.appending(path: "Contents/Info.plist"))?[schluessel] as? String
        }
        guard let kennung = angabe("CFBundleIdentifier", app), angabe("CFBundleIdentifier", frisch) == kennung,
              angabe("CFBundleShortVersionString", frisch).flatMap(Version.init) == version else { throw Fehler.passtNicht }
        if let mindestens = angabe("LSMinimumSystemVersion", frisch), let noetig = Version(mindestens) {
            let system = ProcessInfo.processInfo.operatingSystemVersion
            guard let hier = Version("\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"), hier >= noetig else { throw Fehler.altesSystem(mindestens) }
        }
        var code: SecStaticCode?
        let streng = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(frisch as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, streng, nil) == errSecSuccess else { throw Fehler.beschaedigt }
    }

    /// Öffnet die App wieder, sobald dieser Prozess beendet ist. Vorher würde macOS nur das alte Fenster nach vorn holen.
    static func oeffneNachEnde(_ app: URL) throws {
        let warter = Process()
        warter.executableURL = URL(filePath: "/bin/sh")
        warter.arguments = ["-c", "while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; exec /usr/bin/open \"$1\"", "\(getpid())", app.path]
        try warter.run()
    }

    private final class Beobachter: NSObject, URLSessionTaskDelegate {
        let melde: @Sendable (Progress) -> Void
        init(melde: @escaping @Sendable (Progress) -> Void) { self.melde = melde }
        func urlSession(_: URLSession, didCreateTask aufgabe: URLSessionTask) { melde(aufgabe.progress) }
    }
}
