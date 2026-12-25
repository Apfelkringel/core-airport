import Foundation

/// Liest Dateien aus `/proc` immer in denselben Puffer. Bei tausend Prozessen alle zwei Sekunden zählt jede Speicheranforderung.
final class Prozessdateien {
    private let puffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 65_536, alignment: 16)

    deinit { puffer.deallocate() }

    func lies<Wert>(_ pfad: String, _ deute: (UnsafeRawBufferPointer) -> Wert?) -> Wert? {
        let datei = open(pfad, O_RDONLY | O_CLOEXEC)
        guard datei >= 0 else { return nil }
        defer { close(datei) }
        var laenge = 0
        while laenge < puffer.count {
            let gelesen = read(datei, puffer.baseAddress! + laenge, puffer.count - laenge)
            // Ein Prozess kann zwischen Öffnen und Lesen enden.
            guard gelesen >= 0 else { return nil }
            if gelesen == 0 { break }
            laenge += gelesen
        }
        return deute(UnsafeRawBufferPointer(rebasing: puffer[..<laenge]))
    }

    func text(_ pfad: String) -> String? { lies(pfad) { String(decoding: $0, as: UTF8.self) } }

    func zustand(_ pid: Int) -> Zustand? { lies("/proc/\(pid)/stat", Zustand.init) }

    /// Dem Ordner in `/proc` ist das nicht anzusehen: Wer sich gegen Neugier schützt, scheint dort root zu gehören.
    func nutzer(_ pid: Int) -> UInt32 { lies("/proc/\(pid)/status") { UInt32(truncatingIfNeeded: Self.zahl("Uid:", in: $0)) } ?? 0 }

    /// Mit Leerzeichen zwischen den Argumenten, wie `ps` ihn zeigt.
    func befehl(_ pid: Int) -> String {
        lies("/proc/\(pid)/cmdline") { zeile in
            let ende = zeile.lastIndex { $0 != 0 }.map { $0 + 1 } ?? 0
            return String(decoding: zeile[..<ende].lazy.map { $0 == 0 ? UInt8(ascii: " ") : $0 }, as: UTF8.self)
        } ?? ""
    }

    /// Die erste Zahl hinter einem Wort am Zeilenanfang, sonst 0. Mitten in der Zeile kann es im Namen eines Programms stehen.
    static func zahl(_ wort: StaticString, in text: UnsafeRawBufferPointer) -> Int {
        var ab = 0
        while ab < text.count, let fund = memmem(text.baseAddress! + ab, text.count - ab, wort.utf8Start, wort.utf8CodeUnitCount) {
            let stelle = text.baseAddress!.distance(to: fund)
            ab = stelle + wort.utf8CodeUnitCount
            guard stelle == 0 || text[stelle - 1] == UInt8(ascii: "\n") else { continue }
            return text[ab...].drop { $0 == 32 || $0 == 9 }.prefix { (48...57).contains($0) }.reduce(0) { $0 &* 10 &+ Int($1 - 48) }
        }
        return 0
    }

    /// Der Anführer allein sagt nichts über die anderen Fäden. Einer, der rechnen will, genügt.
    func willEinFadenRechnen(_ pid: Int) -> Bool {
        Self.nummern(in: "/proc/\(pid)/task").contains { faden in lies("/proc/\(pid)/task/\(faden)/stat", Zustand.init)?.willRechnen == true }
    }

    /// Aufsteigend. Eltern stehen damit vor ihren Kindern, siehe `Rechner.nimmAuf`.
    static func nummern(in ordner: String) -> [Int] {
        guard let verzeichnis = opendir(ordner) else { return [] }
        defer { closedir(verzeichnis) }
        var nummern: [Int] = []
        while let eintrag = readdir(verzeichnis) {
            let nummer = withUnsafeBytes(of: &eintrag.pointee.d_name) { name in
                var wert = 0
                for zeichen in name.prefix(while: { $0 != 0 }) {
                    guard (48...57).contains(zeichen) else { return -1 }
                    wert = wert * 10 + Int(zeichen) - 48
                }
                return wert
            }
            if nummer > 0 { nummern.append(nummer) }
        }
        return nummern.sorted()
    }

    /// Wohin eine Verknüpfung zeigt. Gelöschte Dateien kennzeichnet Linux mit einem Zusatz.
    static func ziel(_ pfad: String) -> String? {
        withUnsafeTemporaryAllocation(of: CChar.self, capacity: Int(PATH_MAX)) { puffer in
            let laenge = readlink(pfad, puffer.baseAddress!, puffer.count)
            guard laenge > 0 else { return nil }
            let ziel = String(decoding: UnsafeRawBufferPointer(rebasing: UnsafeRawBufferPointer(puffer)[..<laenge]), as: UTF8.self)
            return ziel.hasSuffix(" (deleted)") ? String(ziel.dropLast(10)) : ziel
        }
    }
}

/// Eine Zeile aus `/proc/<pid>/stat`. Zeiten zählt Linux in Takten.
struct Zustand {
    /// Der Kurzname, wechselt mit jedem neuen Programm. Zum Vergleichen reichen die ersten 16 Zeichen.
    let kennung: SIMD2<UInt64>
    let kurzname: String
    let buchstabe: UInt8
    let elternPID: Int
    let istKern: Bool
    let eigene: Int
    let kinder: Int
    let faeden: Int
    let start: UInt64
    let seiten: Int

    static let takteJeSekunde = Double(sysconf(Int32(_SC_CLK_TCK)))

    var willRechnen: Bool { buchstabe == UInt8(ascii: "R") }
    var istBeendet: Bool { buchstabe == UInt8(ascii: "Z") || buchstabe == UInt8(ascii: "X") }

    init?(_ zeile: UnsafeRawBufferPointer) {
        // Der Kurzname darf selbst Klammern und Leerzeichen enthalten.
        guard let auf = zeile.firstIndex(of: UInt8(ascii: "(")), let zu = zeile.lastIndex(of: UInt8(ascii: ")")), auf < zu, zu + 4 <= zeile.count else { return nil }
        var kennung = SIMD2<UInt64>()
        for (stelle, zeichen) in zeile[(auf + 1)..<zu].prefix(16).enumerated() { kennung[stelle / 8] |= UInt64(zeichen) << UInt64(stelle % 8 * 8) }
        self.kennung = kennung
        kurzname = String(decoding: UnsafeRawBufferPointer(rebasing: zeile[(auf + 1)..<zu]), as: UTF8.self)
        buchstabe = zeile[zu + 2]

        // Ab hier zählt proc(5) von Feld 4 an.
        var felder: (eltern: Int, merkmale: Int, eigene: Int, kinder: Int, faeden: Int, start: Int, seiten: Int) = (0, 0, 0, 0, 0, 0, 0)
        var nummer = 4, wert = 0, istNegativ = false
        for zeichen in zeile[(zu + 4)...] {
            if (48...57).contains(zeichen) {
                wert = wert &* 10 &+ Int(zeichen - 48)
            } else if zeichen == UInt8(ascii: "-") {
                istNegativ = true
            } else {
                let zahl = istNegativ ? -wert : wert
                switch nummer {
                case 4: felder.eltern = zahl
                case 9: felder.merkmale = zahl
                case 14, 15: felder.eigene += zahl
                case 16, 17: felder.kinder += zahl
                case 20: felder.faeden = zahl
                case 22: felder.start = zahl
                case 24: felder.seiten = zahl
                default: break
                }
                if nummer == 24 { break }
                (nummer, wert, istNegativ) = (nummer + 1, 0, false)
            }
        }
        guard nummer == 24 else { return nil }
        elternPID = felder.eltern
        istKern = felder.merkmale & 0x0020_0000 != 0
        eigene = felder.eigene
        kinder = felder.kinder
        faeden = felder.faeden
        start = UInt64(felder.start)
        seiten = felder.seiten
    }
}
