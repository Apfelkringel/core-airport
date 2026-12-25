/// Auf der Platte sieht die App nicht nach, sonst fragt macOS nach dem Zugriff auf das Laufwerk.
public struct Arbeitsort: Equatable, Sendable {
    public internal(set) var vorhaben: String
    public let auftrag: String?
    /// Ohne Sammelordner darüber kann es auch ein Unterordner sein. Dann weiß es der Elternprozess besser.
    public let istVermutung: Bool
    fileprivate let darueber: [String]

    private static let sammelordner: Set<String> = [
        "worktrees", "projects", "projekte", "scratch", "active", "hermesprojects",
        "code", "developer", "dev", "src", "repos", "git", "github", "work", "workspace", "workspaces", "websites", "sites",
    ]

    private static let quellordner: Set<String> = ["quelle", "quellen", "source", "sources"]
    private static let nichtssagend: Set<String> = ["arm64", "x86_64", "bin", "build", "dist", "release", "tmp", "temp"]

    #if os(Linux)
    private static let temporaer = "/tmp/", wurzeln = ["/home/", "/mnt/", "/media/", "/run/media/", "/srv/"]
    /// Was Programme im Home-Ordner für sich ablegen, ist niemandes Vorhaben.
    private static let ablagen = ["/.cache/", "/.config/", "/.local/", "/.var/"]
    #else
    private static let temporaer = "/private/tmp/", wurzeln = ["/Users/", "/Volumes/"]
    private static let ablagen = ["/Library/"]
    #endif

    public init?(_ pfad: String, home: String) {
        let teile = pfad.split(separator: "/").map(String.init)
        // In /tmp liegen auch Ordner mit Kennungen wie `claude-501`, die niemand selbst benannt hat.
        if pfad.hasPrefix(Self.temporaer), let ordner = pfad.dropFirst(Self.temporaer.count).split(separator: "/").first, ordner.wholeMatch(of: /[A-Za-z][A-Za-z-]*/) != nil {
            vorhaben = String(ordner)
            auftrag = nil
            istVermutung = true
            darueber = teile
            return
        }
        guard Self.wurzeln.contains(where: { pfad.hasPrefix($0) }), !Self.ablagen.contains(where: { pfad.hasPrefix(home + $0) }) else { return nil }
        let imHome = pfad.hasPrefix(home + "/")

        if let sammel = teile.firstIndex(where: Self.istSammelordner) {
            guard let hier = teile[(sammel + 1)...].firstIndex(where: { !Self.istSammelordner($0) && !Self.istKennung($0) }) else { return nil }
            // Eigene Ordner der GitHub-Runner wie `_temp`.
            guard !teile[hier].hasPrefix("_") else { return nil }
            vorhaben = Self.ohneBeiwerk(teile[hier])
            let kopie = if let weiter = teile[(hier + 1)...].firstIndex(of: "worktrees") { weiter + 1 }
                else { teile[hier - 1] == "worktrees" ? hier + 1 : teile.count }
            auftrag = kopie < teile.count && !Self.istKennung(teile[kopie]) ? Self.ohneBeiwerk(teile[kopie]) : nil
            istVermutung = false
            darueber = []
        } else if let letzter = teile.prefix(while: { !Self.istWegwerfordner($0) }).last(where: { !Self.quellordner.contains($0.lowercased()) }), teile.count > 2 || imHome, !letzter.hasPrefix("."), !Self.nichtssagend.contains(letzter), !teile.contains(where: { $0.hasPrefix("actions-runner") }) {
            vorhaben = letzter
            auftrag = nil
            istVermutung = true
            darueber = teile
        } else {
            return nil
        }
    }

    /// GitHub-Runner arbeiten unter `_work/<Projekt>/<Projekt>`.
    private static func istSammelordner(_ ordner: String) -> Bool { ordner.hasPrefix("_work") || sammelordner.contains(ordner.lowercased()) }

    private static func istKennung(_ ordner: String) -> Bool { ordner.wholeMatch(of: /(t3-)?[0-9a-f]{8}[0-9a-f-]*/) != nil }

    /// „arbeit-mj6omwqx“: Solche Namen vergeben Programme für Ordner, die sie gleich wieder löschen.
    private static func istWegwerfordner(_ ordner: String) -> Bool { ordner.wholeMatch(of: /.+[-_.](?=[A-Za-z]*\d)(?=\d*[A-Za-z])[A-Za-z0-9]{8,10}/) != nil }

    /// „2026-12-18-lerne-rattle-961c060d“ heißt „lerne-rattle“.
    private static func ohneBeiwerk(_ ordner: String) -> String {
        ordner.wholeMatch(of: /\d{4}-\d\d-\d\d-(.+?)(-[0-9a-f]{8})?/).map { String($0.1) } ?? ordner
    }
}

public struct Vorhabenliste: Sendable {
    private var bekannte: [(name: String, klein: String)] = []
    private var sichere: [String: String] = [:]

    public init() {}

    public mutating func vereinheitliche(_ orte: inout [Int: Arbeitsort]) {
        for ort in orte.values where !ort.istVermutung { sichere[ort.vorhaben.lowercased()] = ort.vorhaben }
        for (pid, ort) in orte where ort.istVermutung {
            if let ordner = ort.darueber.last(where: { sichere[$0.lowercased()] != nil }) { orte[pid]!.vorhaben = sichere[ordner.lowercased()]! }
        }
        for name in Set(orte.values.map(\.vorhaben)).sorted() {
            let klein = name.lowercased()
            if !bekannte.contains(where: { $0.klein == klein }) { bekannte.append((name, klein)) }
        }
        bekannte.sort { ($0.klein.count, $0.klein) < ($1.klein.count, $1.klein) }
        for pid in orte.keys {
            let klein = orte[pid]!.vorhaben.lowercased()
            orte[pid]!.vorhaben = bekannte.first { klein == $0.klein || klein.hasPrefix($0.klein + "-") || klein.hasPrefix($0.klein + "_") }!.name
        }
    }
}
