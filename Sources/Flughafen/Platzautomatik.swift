/// Macht bei Stau von selbst Platz, aber nur, solange jemand am Mac sitzt. Sonst rechnete der Hintergrund langsam, ohne dass es jemandem nützt.
public struct Platzautomatik: Sendable {
    public enum Schritt: Sendable { case beginne, beende }

    private static let zurueck = 60.0, weg = 300.0
    private var fuehrt = false
    /// Hat der Nutzer wieder alle vorgelassen, gilt das bis zum Ende des Staus.
    private var istAbgelehnt = false

    public init() {}

    /// - Parameter ruhe: Sekunden seit der letzten Eingabe mit Maus oder Tastatur.
    public mutating func merke(istAn: Bool, istStau: Bool, ruhe: Double) -> Schritt? {
        if fuehrt, !istAn { istAbgelehnt = true }
        if !istStau { istAbgelehnt = false }
        let soll = istStau && !istAbgelehnt && ruhe < (istAn ? Self.weg : Self.zurueck)
        defer { fuehrt = soll }
        if soll, !istAn { return .beginne }
        return fuehrt && istAn && !soll ? .beende : nil
    }
}
