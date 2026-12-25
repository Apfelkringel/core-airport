import AppKit

/// Findet zu einem klein und ohne Umlaute geschriebenen Wort die richtige Schreibweise: „baeckerei“ wird „Bäckerei“.
@MainActor
enum Rechtschreibung {
    static func berichtige(_ wort: String) -> String {
        let pruefung = NSSpellChecker.shared, bereich = NSRange(location: 0, length: wort.utf16.count)
        let istRichtig = ["de", "en"].contains {
            pruefung.checkSpelling(of: wort, startingAt: 0, language: $0, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        if istRichtig { return wort }
        return ["en", "de"].flatMap { pruefung.guesses(forWordRange: bereich, in: wort, language: $0, inSpellDocumentWithTag: 0) ?? [] }
            .filter { Titel.eingeebnet($0) == wort }
            .max { $0.count(where: \.isUppercase) < $1.count(where: \.isUppercase) } ?? wort
    }
}
