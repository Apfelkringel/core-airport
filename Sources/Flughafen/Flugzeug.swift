#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

public struct Flugzeug: Equatable, Sendable {
    public var ort: CGPoint
    public var hoehe = 0.0
    public var kurs = 0.0
    public var neigung = 0.0

    enum Phase: Equatable, Sendable {
        case amGate, fertig, unterwegs
        case startet(seit: Double), landet(seit: Double)
    }

    static let startdauer = 7.5
    static let rollbahnZeit = 6.5

    private static let rollbahn = -22.0
    private static let bogen = 32.0
    private static let schub = 3.2
    private static let drehung = 2.4
    private static let rolltempo = 260.0

    private static func gate(_ bahn: Int) -> CGPoint { CGPoint(x: Hallenplan.punkt(bahn, quer: Hallenplan.bahnbreite / 2, tief: 0).x, y: 44) }

    static func amGate(_ bahn: Int) -> Flugzeug { Flugzeug(ort: gate(bahn)) }

    static func startend(_ bahn: Int, nach zeit: Double) -> Flugzeug {
        let gate = gate(bahn), winkel = sanft(zeit / schub) * .pi / 2
        var flugzeug = Flugzeug(ort: CGPoint(x: gate.x - bogen * (1 - cos(winkel)), y: gate.y + (rollbahn - gate.y) * sin(winkel)), kurs: winkel / (.pi / 2))
        let rollt = max(0, zeit - schub - 0.4), steigt = max(0, rollt - 1.9)
        flugzeug.ort.x += 75 * rollt * rollt
        flugzeug.hoehe = 34 * steigt * steigt
        flugzeug.neigung = sanft(steigt / 0.8)
        return flugzeug
    }

    static func ankunftsdauer(_ bahn: Int) -> Double { anrollen(bahn) + drehung }
    private static func anrollen(_ bahn: Int) -> Double { (gate(bahn).x + 700) / rolltempo }

    static func landend(_ bahn: Int, nach zeit: Double) -> Flugzeug {
        let gate = gate(bahn), rest = max(0, anrollen(bahn) - zeit)
        let winkel = min(1, max(0, (zeit - anrollen(bahn)) / drehung))
        let bogenwinkel = (1 - (1 - winkel) * (1 - winkel)) * .pi / 2
        return Flugzeug(ort: CGPoint(x: gate.x - Self.bogen * 1.6 * (1 - sin(bogenwinkel)) - rest * rolltempo, y: rollbahn + (gate.y - rollbahn) * (1 - cos(bogenwinkel))),
                        kurs: 1 - bogenwinkel / (.pi / 2))
    }

    private static func sanft(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x * x * (3 - 2 * x)
    }
}
