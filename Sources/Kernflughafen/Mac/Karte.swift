import SwiftUI

extension View {
    /// - Parameter ziel: Worauf die Karte zeigt, in dieser Ansicht. Ohne Angabe auf die ganze.
    func erklaert(_ erklaerung: Erklaerung, an ziel: CGRect? = nil) -> some View { modifier(BeimDrueberfahren(erklaerung: erklaerung, ziel: ziel)) }

    func karte(_ erklaerung: Erklaerung?, an ziel: CGRect? = nil) -> some View {
        anchorPreference(key: Karte.self, value: ziel.map { .rect($0) } ?? .bounds) { anker in erklaerung.map { Karte(erklaerung: $0, ziel: anker) } }
    }

    func zeigtKarten(_ zeiger: Kartenzeiger) -> some View {
        overlayPreferenceValue(Karte.self) { karte in
            GeometryReader { flaeche in
                if let karte {
                    Kartenplatz(ziel: flaeche[karte.ziel], liegtDarueber: karte.erklaerung.liegtDarueber) {
                        Kartenbild(erklaerung: karte.erklaerung)
                        Rectangle().fill(Kartenbild.farbe).frame(width: 11, height: 11).rotationEffect(.degrees(45))
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.12), value: karte == nil)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .environment(zeiger)
    }
}

private struct Karte: PreferenceKey {
    let erklaerung: Erklaerung
    let ziel: Anchor<CGRect>

    static let defaultValue: Karte? = nil
    static func reduce(value: inout Karte?, nextValue: () -> Karte?) { value = value ?? nextValue() }
}

private struct BeimDrueberfahren: ViewModifier {
    let erklaerung: Erklaerung
    let ziel: CGRect?
    @Environment(Kartenzeiger.self) private var zeiger
    @Namespace private var ich

    func body(content: Content) -> some View {
        content
            .onHover { if $0 { zeiger.betritt(ich) } else { zeiger.verlaesst(ich) } }
            .karte(zeiger.offen == AnyHashable(ich) ? erklaerung : nil, an: ziel)
            .accessibilityHint(erklaerung.text)
    }
}

private struct Kartenbild: View {
    static let farbe = Color(red: 0.16, green: 0.19, blue: 0.26)
    let erklaerung: Erklaerung

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(erklaerung.titel).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            Text(erklaerung.text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.88))
            if let nebenbei = erklaerung.nebenbei { Text(nebenbei).font(.system(size: 12)).foregroundStyle(Color(red: 0.7, green: 0.75, blue: 0.83)).padding(.top, 2) }
        }
        .lineSpacing(1.5).monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(Self.farbe, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.14)) }
        .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
    }
}

/// Mittig unter dem Ziel oder darüber, aber immer ganz im Fenster. Die Spitze zeigt trotzdem auf die Mitte.
private struct Kartenplatz: Layout {
    let ziel: CGRect
    let liegtDarueber: Bool
    private static let breite = 290.0, rand = 10.0, luft = 9.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in flaeche: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let karte = subviews[0], spitze = subviews[1]
        let groesse = karte.sizeThatFits(ProposedViewSize(width: Self.breite, height: nil))
        let passtDarunter = ziel.maxY + Self.luft + groesse.height + Self.rand <= flaeche.height
        let passtDarueber = ziel.minY - Self.luft - groesse.height >= Self.rand
        let oben = liegtDarueber ? passtDarueber || !passtDarunter : !passtDarunter && passtDarueber
        let x = min(max(ziel.midX - groesse.width / 2, Self.rand), flaeche.width - Self.rand - groesse.width)
        let y = oben ? ziel.minY - Self.luft - groesse.height : ziel.maxY + Self.luft
        karte.place(at: CGPoint(x: flaeche.minX + x, y: flaeche.minY + y), proposal: ProposedViewSize(groesse))
        let mitte = min(max(ziel.midX, x + 18), x + groesse.width - 18)
        spitze.place(at: CGPoint(x: flaeche.minX + mitte, y: flaeche.minY + (oben ? y + groesse.height - 1 : y + 1)), anchor: .center, proposal: .unspecified)
    }
}
