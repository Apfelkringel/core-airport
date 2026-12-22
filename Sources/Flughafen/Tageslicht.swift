import Foundation

/// Wie hell es draußen gerade ist, geschätzt nach Uhrzeit, Jahreszeit und Zeitzone. Der Standort bleibt unbekannt.
public struct Tageslicht: Equatable, Sendable {
    public let abendrot: Double
    public let nacht: Double

    public init(abendrot: Double, nacht: Double) {
        self.abendrot = abendrot
        self.nacht = nacht
    }

    public init(um zeit: Date, in zone: TimeZone = .current) {
        let hoehe = Self.sonnenhoehe(zeit, zone)
        self.init(abendrot: Self.sanft((10 - hoehe) / 8), nacht: Self.sanft(-hoehe / 7))
    }

    static func sonnenhoehe(_ zeit: Date, _ zone: TimeZone) -> Double {
        let grad = Double.pi / 180, breite = 50 * grad
        let tage = zeit.timeIntervalSince1970 / 86400
        let neigung = -23.44 * grad * cos(2 * .pi * (tage + 10).truncatingRemainder(dividingBy: 365.2425) / 365.2425)
        // Mittags steht die Sonne ungefähr dann am höchsten, wenn die Uhr ohne Sommerzeit zwölf zeigt.
        let ortszeit = tage + (Double(zone.secondsFromGMT(for: zeit)) - zone.daylightSavingTimeOffset(for: zeit)) / 86400
        let stunde = (ortszeit - ortszeit.rounded(.down) - 0.5) * 2 * .pi
        return asin(sin(breite) * sin(neigung) + cos(breite) * cos(neigung) * cos(stunde)) / grad
    }

    private static func sanft(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x * x * (3 - 2 * x)
    }
}
