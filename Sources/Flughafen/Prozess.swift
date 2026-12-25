import Foundation

public struct Prozess: Sendable {
    public let pid: Int
    public let elternPID: Int
    public let willRechnen: Bool
    public let istBeendet: Bool
    public let rechenzeit: Double
    public let speicherGB: Double
    let befehl: String

    #if os(Linux)
    /// Linux führt Prozesse in Gruppen und sagt damit selbst, zu welcher App einer gehört.
    fileprivate let app: String?
    fileprivate let istSystem: Bool
    /// Die Sitzung selbst. Wen sie startet, den hat niemand gestartet, und wer den Elternprozess verliert, landet bei ihr.
    public let istUrsprung: Bool

    public init(pid: Int, elternPID: Int, willRechnen: Bool = false, istBeendet: Bool = false, rechenzeit: Double = 0, speicherGB: Double = 0,
                befehl: String, app: String? = nil, istSystem: Bool = false, istUrsprung: Bool = false) {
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

    private static let temporaer = "--user-data-dir=/tmp/"
    #else
    public var istUrsprung: Bool { pid == 1 }
    private static let temporaer = "--user-data-dir=/var/folders/"

    /// Liest eine Zeile von `ps -o pid=,ppid=,stat=,time=,rss=,command=`.
    public init?(zeile: Substring) {
        let felder = zeile.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true)
        guard felder.count == 6, let pid = Int(felder[0]), let elternPID = Int(felder[1]) else { return nil }
        self.pid = pid
        self.elternPID = elternPID
        willRechnen = felder[2].hasPrefix("R")
        istBeendet = felder[2].hasPrefix("Z")
        rechenzeit = felder[3].split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
        speicherGB = (Double(felder[4]) ?? 0) / 1_048_576
        befehl = String(felder[5])
    }

    /// Ohne Regex: Der würde für jeden Prozess bei jeder Messung neu übersetzt.
    fileprivate var app: String? {
        var pfad = befehl[...]
        if pfad.hasPrefix("/Users/") { pfad = pfad.dropFirst(7).drop { $0 != "/" } }
        // Wer Apps auf ein anderes Laufwerk auslagert, legt sie meist in „Applications“ oder „apps“.
        guard pfad.hasPrefix("/Applications/") || pfad.hasPrefix("/Volumes/"), let anfang = ["/Applications/", "/apps/"].lazy.compactMap({ pfad.firstRange(of: $0) }).first else { return nil }
        let ordner = pfad[anfang.upperBound...].split(separator: "/", omittingEmptySubsequences: false).dropLast()
        return ordner.first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    private static let systemOrte = ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/", "com.apple."]
    fileprivate var istSystem: Bool { Self.systemOrte.contains { befehl.hasPrefix($0) } }
    #endif

    /// Hat er keinen Elternprozess mehr, ist der Test weg und sein Browser noch da.
    fileprivate var hatTestprofil: Bool { befehl.enthaelt(Self.temporaer) }

    fileprivate var istFerngesteuert: Bool { ["--headless", "--remote-debugging-", "--enable-automation", "headless-shell", "headless_shell"].contains { befehl.enthaelt($0) } }
}

private extension String {
    /// Vergleicht nur Bytes, denn gesucht wird immer ASCII. `contains` ist zu langsam für jeden Prozess bei jeder Messung.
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
        prozess.istFerngesteuert || prozess.befehl.enthaelt(" --type=") && prozesse[prozess.elternPID]?.istFerngesteuert == true
    }

    public func programm(_ prozess: Prozess) -> Programm? {
        guard let programm = programme[prozess.pid] else { return nil }
        if istFerngesteuert(prozess), let testbrowser = programm.ferngesteuert { return testbrowser }
        guard programm.istInterpreter else { return programm }
        // Hilfsprozesse nennen kein eigenes Skript. Sie arbeiten für das ihres Elternprozesses.
        var ahn = prozess
        for _ in 0..<8 {
            if let genauer = programm.ausfuehrend(ahn.befehl) { return genauer }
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
        let ergebnis: Ergebnis? = if istVerwaist, prozess.hatTestprofil {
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
