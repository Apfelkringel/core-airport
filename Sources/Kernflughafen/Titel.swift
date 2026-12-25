import Flughafen

/// Macht aus Ordnernamen lesbare Titel: „baue-mir-eine-website-mit“ wird „Website“, „baeckerei“ wird „Bäckerei“, „ios-app“ wird „iOS app“.
@MainActor
enum Titel {
    private static var fertige: [String: String] = [:]

    static func von(_ ordner: String) -> String {
        if let schon = fertige[ordner] { return schon }
        let titel = bilde(ordner)
        fertige[ordner] = titel
        return titel
    }

    private static let vorspann: Set<String> = [
        "baue", "bau", "mach", "mache", "erstelle", "bitte", "kannst", "du", "ich", "will", "mir", "ein", "eine", "einen", "der", "die", "das",
        "create", "make", "build", "please", "can", "you", "me", "a", "an", "the",
    ]
    private static let nachspann: Set<String> = [
        "mit", "und", "für", "fuer", "von", "in", "im", "der", "die", "das", "den", "dem", "ein", "eine", "einen",
        "with", "and", "for", "of", "the", "a", "an", "to",
    ]
    private static let abkuerzungen: Set<String> = ["ai", "api", "ci", "cli", "csv", "io", "ki", "pdf", "pr", "sql", "ui", "url", "ux"]

    private static func bilde(_ ordner: String) -> String {
        if ordner.lowercased().hasPrefix("cliproxy") { return wort(de: "KI-Vermittler", en: "AI gateway") }
        guard ordner == ordner.lowercased() else { return ordner.replacing("_", with: " ") }
        var worte = ordner.replacing(/[-_][0-9a-f]{8,}$/, with: "").split(whereSeparator: { "-_ ".contains($0) }).map(String.init)
        while worte.count > 1, vorspann.contains(worte[0]) { worte.removeFirst() }
        while worte.count > 1, nachspann.contains(worte[worte.count - 1]) { worte.removeLast() }
        guard !worte.isEmpty else { return ordner }
        worte = worte.map { abkuerzungen.contains($0) ? $0.uppercased() : Rechtschreibung.berichtige($0) }
        if worte[0] == worte[0].lowercased() { worte[0] = worte[0].prefix(1).uppercased() + worte[0].dropFirst() }
        return worte.joined(separator: " ")
    }

    static func eingeebnet(_ wort: String) -> String {
        [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")].reduce(wort.lowercased()) { $0.replacing($1.0, with: $1.1) }
    }
}

extension Programm {
    @MainActor var titel: String { skript.map(Titel.von) ?? (istNamenlos ? Titel.von(name) : name) }
}

extension Gruppe {
    @MainActor var titel: String {
        switch self {
        case .vorhaben(let ordner): Titel.von(ordner)
        case .app(let app): app.replacing(/\ \(.+\)$/, with: "")
        case .geister, .macos, .rest: name
        }
    }
}
