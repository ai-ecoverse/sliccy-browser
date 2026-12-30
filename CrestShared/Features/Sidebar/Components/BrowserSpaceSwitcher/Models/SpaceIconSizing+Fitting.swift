import CoreGraphics
import Foundation

/// How a touch sidebar's Space switcher fits its Spaces.
///
/// Fitting takes the largest step of the Space icon scale, from the usual
/// size down to `fittingFloor`, at which every Space lies side by side across
/// the strip, and never draws them larger than usual. Below the floor the
/// strip scrolls with its overflow arrows instead of shrinking further.
/// Fitting moves in the slider's own steps, so a live sidebar resize redraws
/// the crests only as the strip crosses one, not on every frame.
extension SpaceIconSizing {
    // MARK: - Static Variables

    /// The least fitting narrows Spaces to, half their usual size.
    private static let fittingFloor = 0.5

    /// The scales fitting chooses between, largest first, counted in whole
    /// percent so every step lands exactly.
    private static let fittingScales: [CGFloat] = {
        let number = AppearanceNumber.spaceIconScale
        let percent = { (scale: Double) in Int((scale * 100).rounded()) }
        return stride(
            from: percent(number.standard), through: percent(fittingFloor),
            by: -percent(number.step ?? number.standard - fittingFloor)
        ).map { CGFloat($0) / 100 }
    }()

    // MARK: - Actions - Sizing

    /// The scale `spaceCount` Spaces in `style` are drawn at across a strip
    /// `width` wide, when the person set `chosen`.
    ///
    /// When even the floor is too wide, fitting keeps the largest scale that
    /// is still the narrowest: a touch segment stops narrowing at its target
    /// size, so shrinking its crest any further would win no room.
    func scale(chosen: Double, spaceCount: Int, style: CrestSpaceIconPickerStyle, width: CGFloat) -> CGFloat {
        guard fitsStrip else { return largestScale(chosen: chosen) }
        let widths = Self.fittingScales.map { ($0, style.scaled(by: $0).contentWidth(spaceCount: spaceCount)) }
        if let fitting = widths.first(where: { $0.1 <= width }) { return fitting.0 }
        return widths.min { $0.1 < $1.1 }?.0 ?? 1
    }

    /// The largest scale this sizing draws at, which is the room the strip
    /// keeps for its track.
    func largestScale(chosen: Double) -> CGFloat {
        let number = AppearanceNumber.spaceIconScale
        return CGFloat(fitsStrip ? number.standard : number.bounded(chosen))
    }
}
