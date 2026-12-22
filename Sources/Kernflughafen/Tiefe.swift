import QuartzCore

extension CALayer {
    /// `render(in:)` malt Ebenen in ihrer Reihenfolge und beachtet `zPosition` nicht. Ohne das stünden im Film alle vor den Bändern.
    func ordneNachTiefe() {
        guard let kinder = sublayers else { return }
        kinder.forEach { $0.ordneNachTiefe() }
        let geordnet = kinder.enumerated().sorted { ($0.element.zPosition, $0.offset) < ($1.element.zPosition, $1.offset) }.map(\.element)
        if geordnet != kinder { sublayers = geordnet }
    }
}
