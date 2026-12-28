import CoreGraphics

extension StripScene {
    // MARK: - Initializers

    /// A strip of `kind` with its places at `slots`, in order, the empty ones
    /// last. They share `bounds`, or what holds them all for nil.
    init(
        _ kind: StripKind, slots: [CGRect], bounds: CGRect? = nil, reach: CGFloat = 0, readsRightToLeft: Bool
    ) {
        self.init(
            kind: kind, slots: slots.map(LayoutFrame.init),
            bounds: LayoutFrame(bounds ?? slots.reduce(.null) { $0.union($1) }), reach: reach,
            readsRightToLeft: readsRightToLeft)
    }

    // MARK: - Actions - Aiming

    /// Where `core` would land the item of the place `lifted`, or one with no
    /// place for nil, with the pointer at `pointer` holding it `grab` from its
    /// middle; `previous` is the place the core last gave. Nil when the core
    /// can't answer.
    func aim(
        lifted: Int?, isBroughtIn: Bool = false, at pointer: CGPoint, holding grab: CGSize = .zero,
        previous: Int? = nil, by core: CrestCore
    ) -> StripAim? {
        try? core.query(
            AimStrip(
                scene: self, lifted: lifted, broughtIn: isBroughtIn, pointer: CarryPoint(pointer),
                grab: CarryPoint(x: grab.width, y: grab.height), previous: previous))
    }
}
