import Foundation

/// Findet zu einem klein und ohne Umlaute geschriebenen Wort die richtige Schreibweise: „baeckerei“ wird „Bäckerei“.
/// Gefragt werden die Wörterlisten, mit denen auch andere Programme die Rechtschreibung prüfen. Fehlen sie, bleibt das Wort, wie es ist.
@MainActor
enum Rechtschreibung {
    private static let listen = ["en_US", "de_DE"].compactMap { liste($0) }

    private static func liste(_ name: String) -> Data? {
        let ordner = URL(filePath: "/usr/share/hunspell/", directoryHint: .isDirectory)
        guard let daten = try? Data(contentsOf: ordner.appending(path: name + ".dic")), let regeln = try? Data(contentsOf: ordner.appending(path: name + ".aff")) else { return nil }
        return regeln.range(of: Data("SET UTF-8".utf8)) != nil ? daten : ausLatin1(daten)
    }

    /// Von Hand, weil `String(data:encoding:)` für die deutsche Liste eine Sekunde braucht. In Latin-1 ist jedes Byte die Nummer seines Zeichens.
    private static func ausLatin1(_ daten: Data) -> Data {
        var utf8: [UInt8] = []
        utf8.reserveCapacity(daten.count * 9 / 8)
        daten.withUnsafeBytes { for byte in $0 { if byte < 0x80 { utf8.append(byte) } else { utf8 += [0xC0 | byte >> 6, 0x80 | byte & 0x3F] } } }
        return Data(utf8)
    }

    static func berichtige(_ wort: String) -> String {
        guard !wort.isEmpty, !listen.contains(where: { woerter(in: $0, mit: wort).contains(wort) }) else { return wort }
        // Bis hierher steht das Wort genauso in der Liste. Ab hier kann ein Umlaut stehen, und Abkürzungen stehen groß darin.
        let umlaut = ["ae", "oe", "ue", "ss"].compactMap { wort.firstRange(of: $0)?.lowerBound }.min() ?? wort.endIndex
        // Beginnt es damit, bliebe vom Anfang nichts übrig, und alle Wörter kämen in Frage.
        let anfaenge = umlaut > wort.startIndex ? [String(wort[..<umlaut])] : [String(wort.prefix(2)), ["a": "ä", "o": "ö", "u": "ü"][wort.prefix(1)] ?? "ß"]
        return listen.flatMap { liste in Set(anfaenge.flatMap { [$0, $0.prefix(1).uppercased() + $0.dropFirst(), $0.uppercased()] }).flatMap { woerter(in: liste, mit: $0) } }
            .filter { Titel.eingeebnet($0) == wort }
            .max { $0.count(where: \.isUppercase) < $1.count(where: \.isUppercase) } ?? wort
    }

    /// Je Zeile steht ein Wort und hinter einem Schrägstrich, wie es sich beugen lässt.
    private static func woerter(in liste: Data, mit anfang: String) -> [String] {
        let gesucht = Array("\n\(anfang)".utf8)
        return liste.withUnsafeBytes { liste in
            var gefunden: [String] = [], rest = liste[...]
            while let beginn = rest.baseAdresse, let treffer = memmem(beginn, rest.count, gesucht, gesucht.count) {
                let wort = rest[(rest.startIndex + beginn.distance(to: treffer) + 1)...]
                let ende = wort.firstIndex { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "/") } ?? wort.endIndex
                gefunden.append(String(decoding: wort[..<ende], as: UTF8.self))
                rest = wort[ende...]
            }
            return gefunden
        }
    }
}

private extension Slice<UnsafeRawBufferPointer> {
    var baseAdresse: UnsafeRawPointer? { UnsafeRawBufferPointer(rebasing: self).baseAddress }
}
