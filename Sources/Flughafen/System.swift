/// Wie die App den Rechner und sein Betriebssystem nennt.
public enum System {
    #if os(Linux)
    public static let name = "Linux", rechner = wort(de: "Rechner", en: "computer")
    #else
    public static let name = "macOS", rechner = "Mac"
    #endif
}

#if os(Linux)
import Foundation

/// Fehlt in Foundation für Linux.
public struct CGVector: Equatable, Sendable {
    public static let zero = CGVector(dx: 0, dy: 0)
    public var dx, dy: CGFloat

    public init(dx: CGFloat, dy: CGFloat) {
        self.dx = dx
        self.dy = dy
    }
}
#endif
