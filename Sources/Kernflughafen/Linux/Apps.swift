import Flughafen
import Foundation
import Gtk

/// Die installierten Apps. Auf dem Mac steht im Pfad eines Programms, zu welcher App es gehört, unter Linux nur in ihrer Startdatei.
struct Apps {
    struct App: Hashable {
        let name: String
        let startdatei: String
    }

    private var nachKennung: [String: App] = [:]
    private var nachDatei: [String: App] = [:]
    private var nachOrdner: [String: App] = [:]
    private var nachName: [String: App] = [:]

    /// Starten nur etwas anderes. Welche App gemeint ist, sagen erst ihre Argumente.
    private static let starthilfen: Set<String> = ["env", "sh", "bash", "flatpak", "gapplication", "python", "python3", "gjs", "java", "electron", "pkexec", "sudo", "wine", "podman", "docker", "distrobox", "snap", "xdg-open"]
    private static let sammelordner: Set<String> = ["bin", "sbin", "lib", "lib64", "libexec", "games"]

    /// Mehrere Startdateien können dasselbe Programm mit anderen Argumenten rufen. Die App selbst kommt mit den wenigsten aus.
    private var laengen: [String: Int] = [:]

    init() {
        let liste = g_app_info_get_all()
        defer { g_list_free_full(liste) { g_object_unref($0) } }
        var eintrag = liste
        while let hier = eintrag {
            if let info = hier.pointee.data.map(OpaquePointer.init) { merke(info) }
            eintrag = hier.pointee.next
        }
    }

    init(startdateien: [String]) {
        for info in startdateien.compactMap({ g_desktop_app_info_new_from_filename($0) }) {
            merke(info)
            g_object_unref(info.roh)
        }
    }

    private mutating func merke(_ info: OpaquePointer) {
        guard let startdatei = g_desktop_app_info_get_filename(info).map({ String(cString: $0) }) else { return }
        let app = App(name: String(cString: g_app_info_get_name(info)).replacing(/\ \(.+\)$/, with: ""), startdatei: startdatei)
        let kennung = g_app_info_get_id(info).map { String(cString: $0) } ?? (startdatei as NSString).lastPathComponent
        nachKennung[kennung.hasSuffix(".desktop") ? String(kennung.dropLast(8)) : kennung] = app

        guard g_app_info_should_show(info) != 0, let datei = g_app_info_get_executable(info).flatMap(Self.datei), let befehl = g_app_info_get_commandline(info).map({ strlen($0) }),
              befehl < laengen[datei, default: .max] else { return }
        laengen[datei] = befehl
        nachDatei[datei] = app
        nachName[(datei as NSString).lastPathComponent] = app
        merke(ordnerVon: datei, app)
    }

    private static func datei(_ aufruf: UnsafePointer<CChar>) -> String? {
        guard let gefunden = g_find_program_in_path(aufruf) else { return nil }
        defer { g_free(gefunden) }
        guard !starthilfen.contains((String(cString: aufruf) as NSString).lastPathComponent), let echt = realpath(gefunden, nil) else { return nil }
        defer { free(echt) }
        return String(cString: echt)
    }

    /// In einem eigenen Ordner gehört alles der App, auch ihre Hilfsprogramme.
    private mutating func merke(ordnerVon datei: String, _ app: App) {
        let ordner = (datei as NSString).deletingLastPathComponent
        guard !Self.sammelordner.contains((ordner as NSString).lastPathComponent), ordner != NSHomeDirectory(), (ordner as NSString).deletingLastPathComponent != NSHomeDirectory() else { return }
        nachOrdner[ordner] = app
    }

    /// Der Arbeitsbereich startet jede App in einer eigenen Gruppe, zum Beispiel `app-gnome-org.gnome.Nautilus-4711.scope`.
    func app(gruppe: Substring) -> App? {
        var name: Substring
        if gruppe.hasSuffix(".scope") {
            name = gruppe.dropLast(6)
            if let strich = name.lastIndex(of: "-") { name = name[..<strich] }
        } else if gruppe.hasSuffix(".service") {
            name = gruppe.dropLast(8)
            if let klammeraffe = name.firstIndex(of: "@") { name = name[..<klammeraffe] }
        } else {
            return nil
        }
        guard name.hasPrefix("app-") || name.hasPrefix("dbus-") else { return nil }
        // Vor der Kennung kann noch stehen, wer die App gestartet hat.
        while let strich = name.firstIndex(of: "-") {
            name = name[name.index(after: strich)...]
            let kennung = String(name.replacing("\\x2d", with: "-"))
            if let app = nachKennung[kennung] ?? nachName[kennung.lowercased()] { return app }
        }
        return nil
    }

    mutating func app(datei: String) -> App? {
        if let app = nachDatei[datei] { return app }
        if let app = nachName[(datei as NSString).lastPathComponent] {
            // Die Startdatei kann auf ein Skript zeigen, das den Ordner nicht verrät.
            merke(ordnerVon: datei, app)
            return app
        }
        var ordner = datei[...]
        while let strich = ordner.lastIndex(of: "/"), strich > ordner.startIndex {
            ordner = ordner[..<strich]
            if let app = nachOrdner[String(ordner)] { return app }
        }
        return nil
    }
}
