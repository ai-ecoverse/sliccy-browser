import Foundation

/// What the core works out from a look alone, for a look no Space of the read
/// model wears: a setup draft, a preview or a template. A Space's own paint
/// comes with it, as `SpaceSettingsModel.paint`.
extension SpaceBranding {
    // MARK: - Static Variables

    /// The color a Space whose palette is empty, or a view with no Space,
    /// draws with.
    static let fallbackColor = BrandColor.indigo

    private static let paints = CoreAnswerTable<LookPaint>(capacity: 256)

    // MARK: - Variables

    /// This look's paint, as the core works it out.
    var paint: SpacePaint { Self.paints.answer(to: LookPaint(look: self)) }

    /// This look with its paint.
    var painted: PaintedLook { PaintedLook(look: self, paint: paint) }
}

extension LookPaint: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(look)
    }
}

extension SpaceBranding: Hashable {
    /// Looks differ first by their colors, pattern, strengths and the parts of
    /// their crest; equality settles the rest.
    func hash(into hasher: inout Hasher) {
        hasher.combine(colors.colors)
        hasher.combine(bannerPattern)
        hasher.combine(bannerStrength)
        hasher.combine(readabilityFade)
        hasher.combine(gradientAngle)
        hasher.combine(crest.symbol)
        hasher.combine(crest.backplate)
        hasher.combine(crest.fieldDivision)
        hasher.combine(crest.ordinary)
        hasher.combine(crest.trim)
    }
}
