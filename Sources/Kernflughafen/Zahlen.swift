import Flughafen
import Foundation

extension Locale {
    static let anzeige = Locale(identifier: wort(de: "de_DE", en: "en_US"))
}

extension Date {
    var alsDauer: String {
        let minuten = Int(-timeIntervalSinceNow / 60)
        return switch minuten {
        case ..<1: wort(de: "gerade gestartet", en: "just started")
        case ..<120: wort(de: "seit \(minuten) Min.", en: "for \(minuten) min")
        case ..<2880: wort(de: "seit \(minuten / 60) Std.", en: "for \(minuten / 60) h")
        default: wort(de: "seit \(minuten / 1440) Tagen", en: "for \(minuten / 1440) days")
        }
    }

    var alsUhrzeit: String { formatted(FormatStyle(date: .omitted, time: .shortened, locale: .anzeige)) }
}

extension Double {
    private static let stil = FloatingPointFormatStyle<Double>(locale: .anzeige).precision(.fractionLength(0...1))

    var alsZahl: String { formatted(Self.stil) }

    var alsKerne: String {
        let zahl = alsZahl
        return zahl == "1" ? wort(de: "1 Kern", en: "1 core") : wort(de: "\(zahl) Kerne", en: "\(zahl) cores")
    }

    var alsGB: String { self < 0.95 ? "\(Int((self * 1024).rounded())) MB" : "\(alsZahl) GB" }

    var alsRechenzeit: String { self < 3600 ? wort(de: "\(Int((self / 60).rounded())) Min.", en: "\(Int((self / 60).rounded())) min") : "\((self / 3600).alsZahl) \(wort(de: "Std.", en: "h"))" }
}

extension Int {
    var alsSpanne: String {
        switch self {
        case ..<120: wort(de: "\(self) Sekunden", en: "\(self) seconds")
        case ..<7200: wort(de: "\(self / 60) Minuten", en: "\(self / 60) minutes")
        default: wort(de: "\(self / 3600) Stunden", en: "\(self / 3600) hours")
        }
    }
}

extension String {
    /// Die letzten zwei Ordner sagen, wo man ist: „…/laden/kasse“.
    var alsKurzerPfad: String {
        let heim = NSHomeDirectory(), pfad = self == heim || hasPrefix(heim + "/") ? "~" + dropFirst(heim.count) : self, teile = pfad.split(separator: "/")
        return teile.count > 3 ? "…/" + teile.suffix(2).joined(separator: "/") : pfad
    }
}
