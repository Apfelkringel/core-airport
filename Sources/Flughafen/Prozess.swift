public struct Prozess: Sendable {
    public let pid: Int
    public let elternPID: Int
    public let willRechnen: Bool
    public let istBeendet: Bool
    public let rechenzeit: Double
    public let speicherGB: Double
    let befehl: Befehl

    fileprivate let app: String?
    fileprivate let istSystem: Bool
    /// `launchd` oder die Sitzung selbst. Wen sie startet, den hat niemand gestartet, und wer den Elternprozess verliert, landet bei ihr.
    public let istUrsprung: Bool

    #if os(Linux)
    public init(pid: Int, elternPID: Int, willRechnen: Bool, istBeendet: Bool, rechenzeit: Double, speicherGB: Double, befehl: Befehl, app: String?, istSystem: Bool, istUrsprung: Bool) {
        self.pid = pid
        self.elternPID = elternPID
        self.willRechnen = willRechnen
        self.istBeendet = istBeendet
        self.rechenzeit = rechenzeit
        self.speicherGB = speicherGB
        self.befehl = befehl
        self.app = app
        self.istSystem = istSystem
        self.istUrsprung = istUrsprung
    }
    #else
    public init(pid: Int, elternPID: Int, willRechnen: Bool, istBeendet: Bool, rechenzeit: Double, speicherGB: Double, befehl: Befehl) {
        self.pid = pid
        self.elternPID = elternPID
        self.willRechnen = willRechnen
        self.istBeendet = istBeendet
        self.rechenzeit = rechenzeit
        self.speicherGB = speicherGB
        self.befehl = befehl
        app = befehl.app
        istSystem = befehl.istSystem
        istUrsprung = pid == 1
    }
    #endif
}

public struct Zuordnung {
    private let prozesse: [Int: Prozess]
    private let orte: [Int: Arbeitsort]
    private let programme: [Int: Programm]
    private var geerbt: [Int: Ergebnis?] = [:]

    public struct Ergebnis: Sendable {
        public let gruppe: Gruppe
        public var auftrag: String?
    }

    public init(_ prozesse: [Int: Prozess], orte: [Int: Arbeitsort], programme: [Int: Programm] = [:]) {
        self.prozesse = prozesse
        self.orte = orte
        self.programme = programme
    }

    public mutating func ergebnis(_ prozess: Prozess) -> Ergebnis {
        suche(prozess) ?? Ergebnis(gruppe: prozess.istSystem ? .macos : .rest)
    }

    /// Hilfsprozesse eines Browsers verraten nicht, ob ihn ein Mensch oder ein Programm bedient. Das weiß nur der Hauptprozess.
    func istFerngesteuert(_ prozess: Prozess) -> Bool {
        prozess.befehl.istFerngesteuert || prozess.befehl.istHilfsprozess && prozesse[prozess.elternPID]?.befehl.istFerngesteuert == true
    }

    public func programm(_ prozess: Prozess) -> Programm? {
        guard let programm = programme[prozess.pid] else { return nil }
        if istFerngesteuert(prozess), let testbrowser = programm.ferngesteuert { return testbrowser }
        guard programm.istInterpreter else { return programm }
        // Hilfsprozesse nennen kein eigenes Skript. Sie arbeiten für das ihres Elternprozesses.
        var ahn = prozess
        for _ in 0..<8 {
            if let genauer = programm.ausfuehrend(ahn.befehl.aufruf) { return genauer }
            guard let eltern = prozesse[ahn.elternPID], programme[eltern.pid] == programm else { break }
            ahn = eltern
        }
        return programm
    }

    private mutating func suche(_ prozess: Prozess) -> Ergebnis? {
        if let schon = geerbt[prozess.pid] { return schon }
        // Vorab eintragen: Wiederverwendete PIDs können einen Kreis bilden.
        geerbt.updateValue(nil, forKey: prozess.pid)
        let vomEltern = prozesse[prozess.elternPID].flatMap { suche($0) }
        let istVerwaist = prozess.elternPID == 1 || prozesse[prozess.elternPID]?.istUrsprung == true
        let ergebnis: Ergebnis? = if istVerwaist, prozess.befehl.hatTestprofil {
            Ergebnis(gruppe: .geister)
        } else if vomEltern?.gruppe == .geister {
            vomEltern
        } else if let vomEltern, case .vorhaben = vomEltern.gruppe, orte[prozess.pid]?.istVermutung != false {
            vomEltern
        } else if let ort = orte[prozess.pid] {
            Ergebnis(gruppe: .vorhaben(ort.vorhaben), auftrag: ort.auftrag)
        } else {
            vomEltern ?? prozess.app.map { Ergebnis(gruppe: .app($0)) }
        }
        geerbt.updateValue(ergebnis, forKey: prozess.pid)
        return ergebnis
    }
}
