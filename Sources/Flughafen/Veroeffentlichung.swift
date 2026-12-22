import Foundation

public struct Version: Hashable, Comparable, Sendable, CustomStringConvertible {
    private let stellen: [Int]

    /// Liest „3.1“, „3.1.2“ und die Marken auf GitHub („v3.1“).
    public init?(_ text: String) {
        guard let treffer = text.wholeMatch(of: /v?([0-9]{1,6})\.([0-9]{1,6})(?:\.([0-9]{1,6}))?/) else { return nil }
        stellen = [treffer.1, treffer.2, treffer.3 ?? "0"].compactMap { Int($0) }
    }

    public static func < (a: Version, b: Version) -> Bool { a.stellen.lexicographicallyPrecedes(b.stellen) }
    public var description: String { (stellen[2] == 0 ? stellen.dropLast() : stellen).map(String.init).joined(separator: ".") }
}

/// Eine fertige Fassung zum Herunterladen, wie GitHub sie beschreibt.
public struct Veroeffentlichung: Equatable, Sendable {
    public struct Unlesbar: Error {}

    public let version: Version
    public let neuigkeiten: [String]
    public let seite: URL
    public let paket: URL
    /// SHA-256 als Hexzahl. Ohne sie wird nichts installiert.
    public let pruefsumme: String

    public init(github daten: Data, sprache: Sprache = .hier) throws {
        struct Antwort: Decodable {
            struct Anhang: Decodable {
                let name: String, digest: String?, browser_download_url: URL
            }
            let tag_name: String, body: String?, html_url: URL, assets: [Anhang]
        }
        let antwort = try JSONDecoder().decode(Antwort.self, from: daten)
        guard let version = Version(antwort.tag_name), let anhang = antwort.assets.first(where: { $0.name == sprache.paketname }),
              let summe = anhang.digest?.wholeMatch(of: /sha256:([0-9a-f]{64})/)?.1 else { throw Unlesbar() }
        self.version = version
        seite = antwort.html_url
        paket = anhang.browser_download_url
        pruefsumme = String(summe)
        // Der Text auf GitHub ist englisch, darunter steht dasselbe auf Deutsch.
        let teile = (antwort.body ?? "").replacing("\r\n", with: "\n").split(separator: "## Deutsch\n", maxSplits: 1, omittingEmptySubsequences: false)
        neuigkeiten = (sprache == .deutsch ? teile.last : teile.first)?.split(separator: "\n").filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) } ?? []
    }
}

private extension Sprache {
    var paketname: String { self == .deutsch ? "Kernflughafen.zip" : "Core-Airport.zip" }
}
