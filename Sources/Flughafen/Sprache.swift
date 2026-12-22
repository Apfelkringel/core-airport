import Foundation

/// Aus demselben Code entstehen zwei Apps: „Kernflughafen“ und „Core Airport“. Welche es ist, steht in der Info.plist.
public enum Sprache: String, Sendable {
    case deutsch = "de", englisch = "en"

    public static let hier = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDevelopmentRegion") as? String).flatMap(Sprache.init) ?? .deutsch
}

public func wort(de deutsch: String, en englisch: String) -> String { Sprache.hier == .deutsch ? deutsch : englisch }
