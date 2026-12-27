import Foundation

/// Eine Befehlszeile und was sie verrät. Sie zu deuten dauert, deshalb geschieht es nur einmal je Prozess.
public struct Befehl: Sendable {
    let text: String
    let aufruf: Aufruf?
    let istFerngesteuert: Bool
    let istHilfsprozess: Bool
    let hatTestprofil: Bool

    #if os(Linux)
    private static let temporaer = "--user-data-dir=/tmp/"
    #else
    /// Linux führt Prozesse in Gruppen und sagt damit selbst, zu welcher App einer gehört. Hier verrät es nur der Pfad.
    let app: String?
    let istSystem: Bool
    private static let temporaer = "--user-data-dir=/var/folders/"
    #endif

    public init(_ text: String) {
        self.text = text
        aufruf = Aufruf(text)
        istFerngesteuert = ["--headless", "--remote-debugging-", "--enable-automation", "headless-shell", "headless_shell"].contains { text.enthaelt($0) }
        istHilfsprozess = text.enthaelt(" --type=")
        hatTestprofil = text.enthaelt(Self.temporaer)
        #if !os(Linux)
        app = Self.app(in: text)
        istSystem = Self.systemOrte.contains(where: text.hasPrefix)
        #endif
    }

    #if !os(Linux)
    private static func app(in befehl: String) -> String? {
        var pfad = befehl[...]
        if pfad.hasPrefix("/Users/") { pfad = pfad.dropFirst(7).drop { $0 != "/" } }
        // Wer Apps auf ein anderes Laufwerk auslagert, legt sie meist in „Applications“ oder „apps“.
        guard pfad.hasPrefix("/Applications/") || pfad.hasPrefix("/Volumes/"), let anfang = ["/Applications/", "/apps/"].lazy.compactMap({ pfad.firstRange(of: $0) }).first else { return nil }
        let ordner = pfad[anfang.upperBound...].split(separator: "/", omittingEmptySubsequences: false).dropLast()
        return ordner.first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    private static let systemOrte = ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/", "com.apple."]
    #endif
}

private extension String {
    /// Vergleicht nur Bytes, denn gesucht wird immer ASCII.
    func enthaelt(_ wort: String) -> Bool {
        var text = self, wort = wort
        return text.withUTF8 { text in
            wort.withUTF8 { wort in
                guard let hier = text.baseAddress, let gesucht = wort.baseAddress else { return false }
                return memmem(hier, text.count, gesucht, wort.count) != nil
            }
        }
    }
}
