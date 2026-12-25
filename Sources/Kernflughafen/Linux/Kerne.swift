import Foundation
import Gtk

/// Welche Kerne der Rechner hat. Linux zählt die sparsamen meist zuletzt, in der Halle stehen sie wie auf dem Mac zuerst.
enum Kerne {
    static let alle = lies("/sys/devices/system/cpu/online") ?? Array(0..<sysconf(Int32(_SC_NPROCESSORS_ONLN)))

    static let sparsame: [Int] = {
        let genannte = lies("/sys/devices/cpu_atom/cpus")?.filter(Set(alle).contains) ?? []
        if !genannte.isEmpty { return genannte.count < alle.count ? genannte : [] }
        // Auf ARM steht statt der Bauart, wie viel ein Kern schafft.
        let leistung = alle.map { kern in (try? String(contentsOfFile: "/sys/devices/system/cpu/cpu\(kern)/cpu_capacity", encoding: .utf8)).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0 }
        let hoechste = leistung.max() ?? 0
        return zip(alle, leistung).filter { $1 * 4 < hoechste * 3 }.map(\.0)
    }()

    static let reihe = sparsame + alle.filter { !Set(sparsame).contains($0) }

    /// Hierher muss, wer hinten ansteht. Sind alle Kerne gleich, bleibt den anderen der größte Teil.
    static let hinten = sparsame.isEmpty ? Array(alle.suffix(max(1, alle.count / 4))) : sparsame

    /// Eine Liste wie „0-7,10“.
    static func deute(_ liste: String) -> [Int]? {
        var kerne: [Int] = []
        for teil in liste.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",") {
            let grenzen = teil.split(separator: "-").compactMap { Int($0) }
            guard let von = grenzen.first, let bis = grenzen.last, von <= bis else { return nil }
            kerne += von...bis
        }
        return kerne.isEmpty ? nil : kerne
    }

    private static func lies(_ pfad: String) -> [Int]? { (try? String(contentsOfFile: pfad, encoding: .utf8)).flatMap(deute) }
}

/// Auf welchen Kernen ein Faden rechnen darf.
struct Kernmaske: Equatable, Sendable {
    private var woerter = [UInt64](repeating: 0, count: 16)

    static let alle = Kernmaske(Kerne.alle), hinten = Kernmaske(Kerne.hinten)

    init(_ kerne: [Int]) {
        for kern in kerne where kern < 1024 { woerter[kern / 64] |= 1 << UInt64(kern % 64) }
    }

    init?(faden: Int32) {
        let ergebnis = woerter.withUnsafeMutableBytes { faden_lies_kerne(faden, UInt($0.count), $0.baseAddress) }
        guard ergebnis == 0 else { return nil }
    }

    func setze(faden: Int32) {
        _ = woerter.withUnsafeBytes { faden_setze_kerne(faden, UInt($0.count), $0.baseAddress) }
    }
}

struct KernTakte {
    let gesamt: UInt64
    let untaetig: UInt64

    static let sparkerne = Kerne.sparsame.count

    func auslastung(seit alt: KernTakte) -> Double {
        // Die Zeit ohne Arbeit läuft bei Linux gelegentlich ein Stück zurück.
        guard gesamt > alt.gesamt else { return 0 }
        let frei = untaetig > alt.untaetig ? Double(untaetig - alt.untaetig) : 0
        return max(0, 1 - frei / Double(gesamt - alt.gesamt))
    }

    /// In der Reihenfolge der Schalter.
    static func lesen() -> [KernTakte] {
        guard let text = try? String(contentsOfFile: "/proc/stat", encoding: .utf8) else { return [] }
        var takte: [Int: KernTakte] = [:]
        for zeile in text.split(separator: "\n").lazy.prefix(while: { $0.hasPrefix("cpu") }) {
            let felder = zeile.dropFirst(3).split(separator: " ").compactMap { UInt64($0) }
            // Die erste Zeile fasst alle Kerne zusammen und beginnt mit einem Leerzeichen.
            guard !zeile.hasPrefix("cpu "), felder.count >= 9 else { continue }
            // Danach folgen Zeiten für virtuelle Maschinen, die schon mitgezählt sind.
            takte[Int(felder[0])] = KernTakte(gesamt: felder[1...8].reduce(0, +), untaetig: felder[4] + felder[5])
        }
        return Kerne.reihe.compactMap { takte[$0] }
    }
}
