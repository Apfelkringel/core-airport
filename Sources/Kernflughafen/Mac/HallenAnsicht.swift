import AppKit
import Flughafen

final class HallenAnsicht: NSView {
    private let welt = CALayer()
    private var schalter: [SchalterEbene] = []
    private var bahnen: [BahnEbene] = []
    private var vorfeld: VorfeldEbene?
    private var raum: [LichtEbene] = []
    private var beleuchtet: Tageslicht?
    private var figuren: [Figur.ID: FigurEbene] = [:]
    private var istAufgebaut = false
    private var takt: CADisplayLink?
    private let namensschild = CALayer()

    var gestreift: Int?
    var gewaehlt: Gruppe?
    var hervorgehoben: Posten.ID?
    /// Das Schild geht mit der Figur mit, bis der Zeiger sich wieder bewegt.
    var genannt: Figur? {
        didSet {
            guard genannt?.id != oldValue?.id else { return }
            namensschild.isHidden = true
            guard let genannt else { return }
            let schild = Bilder.namensschild(genannt)
            namensschild.contents = schild
            namensschild.bounds.size = CGSize(width: Double(schild.width) / Bilder.schaerfe, height: Double(schild.height) / Bilder.schaerfe)
        }
    }

    var tageslicht = Tageslicht(abendrot: 0, nacht: 0)

    var vorJedemBild: (Double) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let grund = CALayer()
        grund.isGeometryFlipped = true
        layer = grund
        wantsLayer = true
        clipsToBounds = true
        welt.anchorPoint = .zero
        welt.bounds.size = Hallenplan.groesse
        grund.addSublayer(welt)
        namensschild.anchorPoint = CGPoint(x: 0.5, y: 1)
        namensschild.minificationFilter = .trilinear
        namensschild.zPosition = 10_000
    }

    required init?(coder: NSCoder) { fatalError("nicht vorgesehen") }

    override var isFlipped: Bool { true }

    func zeigeHand(_ an: Bool) { (an ? NSCursor.pointingHand : .arrow).set() }

    var istZuSehen: Bool { window?.occlusionState.contains(.visible) ?? false }

    func ansichtspunkt(_ stelle: CGPoint) -> CGPoint {
        CGPoint(x: welt.position.x + stelle.x * massstab, y: welt.position.y + stelle.y * massstab)
    }

    private func hallenpunkt(_ ort: CGPoint) -> CGPoint? {
        massstab > 0 ? CGPoint(x: (ort.x - welt.position.x) / massstab, y: (ort.y - welt.position.y) / massstab) : nil
    }

    func bahn(bei ort: CGPoint) -> Int? { hallenpunkt(ort).flatMap(Hallenplan.bahn) }

    func figur(bei ort: CGPoint) -> Figur.ID? {
        guard let ziel = hallenpunkt(ort) else { return nil }
        return figuren.filter { $0.value.trifft(ziel) }.max { $0.value.zPosition < $1.value.zPosition }?.key
    }

    enum Gegenstand: Hashable { case schalter(Int), schild(Int) }

    func gegenstand(bei ort: CGPoint) -> Gegenstand? {
        let alle = schalter.indices.map(Gegenstand.schalter) + bahnen.indices.map(Gegenstand.schild)
        return alle.first { rahmen($0)?.contains(ort) ?? false }
    }

    func rahmen(_ gegenstand: Gegenstand) -> CGRect? {
        let (ebene, teil) = switch gegenstand {
        case .schalter(let nummer): schalter[nummer].schild
        case .schild(let nummer): bahnen[nummer].schild
        }
        guard !ebene.isHidden else { return nil }
        let rahmen = welt.convert(teil, from: ebene)
        return CGRect(origin: ansichtspunkt(rahmen.origin), size: CGSize(width: rahmen.width * massstab, height: rahmen.height * massstab))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        takt?.invalidate()
        takt = window == nil ? nil : displayLink(target: self, selector: #selector(naechstesBild))
        // Jedes Bild muss auch der WindowServer neu zusammensetzen. Bei vollen 144 Hz kostete das einen halben Kern.
        takt?.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 48, preferred: 48)
        takt?.add(to: .main, forMode: .common)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(ruheVerdeckt), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        ruheVerdeckt()
    }

    @objc private func ruheVerdeckt() { takt?.isPaused = !istZuSehen }

    @objc private func naechstesBild(_ takt: CADisplayLink) { vorJedemBild(takt.targetTimestamp - takt.timestamp) }

    private var istDunkel: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private static let zuSehen = CGRect(x: 0, y: -Hallenplan.vorfeld, width: Hallenplan.groesse.width, height: Hallenplan.groesse.height + Hallenplan.vorfeld)
    private var massstab: Double { min(bounds.width / Self.zuSehen.width, bounds.height / Self.zuSehen.height) }

    override func layout() {
        super.layout()
        ohneUebergang {
            welt.setAffineTransform(CGAffineTransform(scaleX: massstab, y: massstab))
            welt.position = CGPoint(x: bounds.midX - Self.zuSehen.midX * massstab, y: bounds.midY - Self.zuSehen.midY * massstab)
        }
        // Schriften neu zu zeichnen dauert zu lang für jedes Bild einer Größenänderung. Bis sie steht, skalieren sie mit.
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(schaerfe), object: nil)
        perform(#selector(schaerfe), with: nil, afterDelay: 0.1, inModes: [.common])
    }

    @objc private func schaerfe() { ohneUebergang { schaerfeTexte(welt) } }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        istAufgebaut = false
    }

    private func schaerfeTexte(_ ebene: CALayer) {
        if ebene is Beschriftung { ebene.contentsScale = (window?.backingScaleFactor ?? 2) * max(1, massstab) }
        ebene.sublayers?.forEach(schaerfeTexte)
    }

    private func baueAuf(_ simulation: Simulation) {
        welt.sublayers = nil
        figuren = [:]
        let bilder = Modelle.beiJedemLicht(istDunkel ? "halle-dunkel" : "halle-hell")
        raum = Self.raum(bilder)
        raum.forEach(welt.addSublayer)
        let vorfeld = VorfeldEbene(halle: bilder)
        vorfeld.ebenen.forEach(welt.addSublayer)
        self.vorfeld = vorfeld
        schalter = simulation.schalter.enumerated().map { SchalterEbene(nummer: $0, von: simulation.schalter.count, istLangsam: $1.istLangsam) }
        bahnen = (0..<Hallenplan.bahnen).map { BahnEbene($0, kerne: simulation.schalter.count) }
        (schalter.flatMap(\.ebenen) + bahnen.flatMap(\.ebenen)).forEach(welt.addSublayer)
        welt.addSublayer(namensschild)
        schaerfeTexte(welt)
        beleuchtet = nil
        istAufgebaut = true
    }

    private static func raum(_ bilder: [CGImage]) -> [LichtEbene] {
        let mitte = Modelle.hallenrahmen, weit = 4000.0, saum = 0.001
        let spalten = [(mitte.minX - weit, weit, 0, saum), (mitte.minX, mitte.width, 0, 1), (mitte.maxX, weit, 1 - saum, saum)]
        let zeilen = [(mitte.minY - weit, weit, 0, saum), (mitte.minY, mitte.height, 0, 1), (mitte.maxY, weit, 1 - saum, saum)]
        return spalten.flatMap { x, breite, bildX, bildBreite in
            zeilen.map { y, hoehe, bildY, bildHoehe in
                let teil = LichtEbene(bilder, in: CGRect(x: x, y: y, width: breite, height: hoehe),
                                      ausschnitt: CGRect(x: bildX, y: bildY, width: bildBreite, height: bildHoehe))
                teil.zPosition = -1
                return teil
            }
        }
    }

    func zeige(_ simulation: Simulation) {
        let ruhig = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        ohneUebergang {
            if !istAufgebaut || schalter.count != simulation.schalter.count { baueAuf(simulation) }
            beleuchte()
            vorfeld?.zeige(simulation)
            zeigePersonen(simulation, ruhig: ruhig)
            let gewaehlte = gewaehlt.map(simulation.bahn)
            for (nummer, ebene) in bahnen.enumerated() { ebene.leuchte(nummer == gewaehlte ? 0.3 : nummer == gestreift ? 0.14 : 0) }
            for (nummer, ebene) in schalter.enumerated() { ebene.zeige(simulation.schalter[nummer], simulation.bedienung(nummer), ruhig: ruhig) }
        }
    }

    private func beleuchte() {
        let licht = Tageslicht(abendrot: (tageslicht.abendrot * 24).rounded() / 24, nacht: (tageslicht.nacht * 24).rounded() / 24)
        guard licht != beleuchtet else { return }
        beleuchtet = licht
        raum.forEach { $0.beleuchte(licht) }
        vorfeld?.beleuchte(licht)
    }

    func beschrifte(_ simulation: Simulation) {
        guard istAufgebaut else { return }
        ohneUebergang {
            zip(bahnen, simulation.bahnen).forEach { $0.zeige($1) }
            zip(schalter, simulation.schalter).forEach { $0.beschrifte($1) }
        }
    }

    private func zeigePersonen(_ simulation: Simulation, ruhig: Bool) {
        var verschwunden = figuren
        namensschild.isHidden = true
        let gemeint = hervorgehoben.map { (bahn: simulation.bahn($0.gruppe), programm: $0.programm) }
        for person in simulation.personen {
            verschwunden[person.id] = nil
            let ebene = figuren[person.id] ?? neueEbene(person.figur)
            let passt = gemeint.map { $0.bahn == person.figur.bahn && $0.programm == person.figur.programm } ?? true
            ebene.zeige(person, deckkraft: person.deckkraft * (passt ? 1 : 0.25), ruhig: ruhig)
            if person.id == genannt?.id {
                namensschild.isHidden = false
                namensschild.position = CGPoint(x: person.ort.x, y: person.ort.y + FigurEbene.blasenspitze)
            }
        }
        for (id, ebene) in verschwunden {
            ebene.removeFromSuperlayer()
            figuren[id] = nil
        }
    }

    private func neueEbene(_ figur: Figur) -> FigurEbene {
        let ebene = FigurEbene(figur)
        figuren[figur.id] = ebene
        welt.addSublayer(ebene)
        return ebene
    }

    func ordneNachTiefe() { ohneUebergang { welt.ordneNachTiefe() } }

    private func ohneUebergang(_ aenderung: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        aenderung()
        CATransaction.commit()
    }
}

@MainActor
private final class FigurEbene: CALayer {
    private let koerper = CALayer()
    private let kopf = CALayer()
    private let spiegelung = CALayer()
    private let spiegelkoerper = CALayer()
    private let koffer = CALayer()
    private let kofferImBoden = CALayer()
    private let hatKoffer: Bool
    private let bogen: Modelle.Bogen
    private var blase: CALayer?
    private var gezeigt: (ort: CGPoint, deckkraft: Double, zelle: Int, kofferplatz: CGVector)?
    private static let kopfhoehe = 18.0
    /// Hier zeigt eine Sprechblase auf den Kopf.
    static let blasenspitze = -kopfhoehe - Bilder.kopfGroesse.height + 9

    init(_ figur: Figur) {
        bogen = Modelle.reisende(figur)
        hatKoffer = figur.koffer > 0
        super.init()
        bogen.zeige(0, auf: koerper, bei: .zero)
        kopf.anchorPoint = CGPoint(x: 0.5, y: 1)
        kopf.bounds.size = Bilder.kopfGroesse
        kopf.position = CGPoint(x: 0, y: -Self.kopfhoehe)
        kopf.contents = Bilder.kopf(figur.programm)
        kopf.minificationFilter = .trilinear
        if figur.istGeist { kopf.opacity = 0.8 }
        [koerper, kopf].forEach(addSublayer)
        if hatKoffer {
            Modelle.koffer.zeige(0, auf: koffer, bei: .zero)
            koffer.setAffineTransform(CGAffineTransform(scaleX: figur.koffer, y: figur.koffer))
            addSublayer(koffer)
        }
        if !figur.istGeist { spiegele(figur) }
    }

    override init(layer: Any) {
        let vorlage = layer as! FigurEbene
        bogen = vorlage.bogen
        hatKoffer = vorlage.hatKoffer
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError("nicht vorgesehen") }

    func trifft(_ ziel: CGPoint) -> Bool {
        let kopf = Bilder.kopfGroesse, hoehe = Self.kopfhoehe + kopf.height
        return CGRect(x: position.x - kopf.width / 2, y: position.y - hoehe, width: kopf.width, height: hoehe).contains(ziel)
    }

    private func spiegele(_ figur: Figur) {
        Modelle.imBoden(figur).zeige(0, auf: spiegelkoerper, bei: .zero)
        let spiegelkopf = CALayer()
        spiegelkopf.anchorPoint = kopf.anchorPoint
        spiegelkopf.bounds = kopf.bounds
        spiegelkopf.position = kopf.position
        spiegelkopf.contents = Bilder.kopfImBoden(figur.programm, hoehe: Self.kopfhoehe)
        spiegelkopf.minificationFilter = .trilinear
        [spiegelkoerper, spiegelkopf].forEach(spiegelung.addSublayer)
        if hatKoffer {
            Modelle.kofferImBoden.zeige(0, auf: kofferImBoden, bei: .zero)
            kofferImBoden.setAffineTransform(koffer.affineTransform())
            spiegelung.addSublayer(kofferImBoden)
        }
        spiegelung.setAffineTransform(CGAffineTransform(scaleX: 1, y: -1))
        spiegelung.zPosition = -1
        addSublayer(spiegelung)
    }

    func zeige(_ person: Person, deckkraft: Double, ruhig: Bool) {
        if let ansage = person.ansage {
            sage(ansage, seit: person.ansageAlter)
        } else if let alt = blase {
            alt.removeFromSuperlayer()
            blase = nil
        }
        let ort = person.ort
        let takt = person.gelaufen / 44
        let zelle = ruhig || person.schwung < 0.05 ? 0 : Modelle.schritt(takt, blick: Modelle.blick(nach: person.richtung))
        let kofferplatz = hatKoffer ? person.kofferplatz : .zero
        if let gezeigt, gezeigt == (ort, deckkraft, zelle, kofferplatz) { return }
        if zelle != gezeigt?.zelle {
            koerper.contentsRect = bogen.ausschnitt(zelle)
            spiegelkoerper.contentsRect = koerper.contentsRect
        }
        if hatKoffer, kofferplatz != gezeigt?.kofferplatz {
            koffer.position = CGPoint(x: kofferplatz.dx, y: kofferplatz.dy)
            koffer.zPosition = kofferplatz.dy < 0 ? -0.5 : 1
            koffer.contentsRect = Modelle.koffer.ausschnitt(Modelle.blick(nach: CGVector(dx: -kofferplatz.dx, dy: -kofferplatz.dy), von: 16))
            kofferImBoden.position = CGPoint(x: kofferplatz.dx, y: -kofferplatz.dy)
            kofferImBoden.contentsRect = koffer.contentsRect
        }
        // Nur der blanke Boden spiegelt, der Teppich in den Bahnen nicht.
        let bisTeppich = max(0, min(1, (Hallenplan.bahnBeginn - ort.y) / 40))
        spiegelung.isHidden = bisTeppich == 0
        spiegelung.opacity = Modelle.spiegelung * Float(bisTeppich)
        gezeigt = (ort, deckkraft, zelle, kofferplatz)
        zPosition = ort.y
        opacity = Float(deckkraft)
        position = ort
        let wippen = zelle == 0 ? 0 : person.schwung
        kopf.position.y = -Self.kopfhoehe - abs(cos(takt * 2 * .pi)) * 1.2 * wippen
        kopf.setAffineTransform(CGAffineTransform(rotationAngle: sin(takt * 2 * .pi) * 0.05 * wippen))
    }

    private func sage(_ ansage: Ansage, seit alter: Double) {
        if blase == nil {
            let neu = CALayer()
            let groesse = Bilder.ansageGroesse
            neu.frame = CGRect(x: -groesse.width / 2, y: Self.blasenspitze - groesse.height, width: groesse.width, height: groesse.height)
            neu.contents = Bilder.ansagen[ansage]
            neu.minificationFilter = .trilinear
            addSublayer(neu)
            blase = neu
        }
        if alter < 0.4 { blase?.opacity = Float(min(1, alter / 0.2)) }
    }
}
