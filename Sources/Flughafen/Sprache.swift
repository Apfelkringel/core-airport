import Foundation

/// Aus demselben Code entstehen zwei Mac-Apps: „Kernflughafen“ und „Core Airport“. Welche es ist, steht in der Info.plist. Unter Linux entscheidet die Sprache des Systems.
public enum Sprache: String, Sendable {
    case deutsch = "de", englisch = "en"

    #if os(Linux)
    public static let hier: Sprache = {
        let umgebung = ProcessInfo.processInfo.environment
        let gewaehlte = ["LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"].lazy.compactMap { umgebung[$0] }.first { !$0.isEmpty }
        return gewaehlte?.hasPrefix("de") == true ? .deutsch : .englisch
    }()
    #else
    public static let hier = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDevelopmentRegion") as? String).flatMap(Sprache.init) ?? .deutsch
    #endif
}

public func wort(de deutsch: String, en englisch: String) -> String { Sprache.hier == .deutsch ? deutsch : englisch }
