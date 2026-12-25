import Flughafen

enum Farben {
    static let gelb = hex(0xFFC92E)
    static let tinte = hex(0x23262B)

    /// Je Bahn von links nach rechts, passend zu den Figuren aus `Modelle/reisende.py`.
    static let bahnen = [0x9A93EE, 0x5BA3EA, 0xEE9DB9, 0x43BE93, 0xEF9F27, 0xE9706F, 0xB3B3B3].map(hex)
}

extension Ansage {
    var text: String {
        switch self {
        case .nochmal: wort(de: "nochmal", en: "again")
        case .fertig: wort(de: "fertig", en: "done")
        case .pause: wort(de: "Pause", en: "break")
        }
    }
}
