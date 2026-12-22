/// Bei Stau gehen Apps vor, aber nur, solange jemand am Mac sitzt. Sonst rechnete der Hintergrund langsam, ohne dass es jemandem nützt.
public enum Platzautomatik {
    private static let zurueck = 60.0, weg = 300.0

    /// - Parameter ruhe: Sekunden seit der letzten Eingabe mit Maus oder Tastatur.
    public static func machtPlatz(schon istAn: Bool, istStau: Bool, ruhe: Double) -> Bool { istStau && ruhe < (istAn ? weg : zurueck) }
}
