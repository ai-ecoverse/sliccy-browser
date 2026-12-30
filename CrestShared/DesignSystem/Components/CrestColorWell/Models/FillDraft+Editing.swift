import Foundation

/// A fill as the color popover edits it. The core places the colors it adds
/// and turns linked ones; the popover keeps the draft between edits.
extension FillDraft {
    // MARK: - Initializers

    /// `fill` as it stands, every color the person's.
    init(_ fill: ColorFill) {
        self.init(
            fill: fill, stops: fill.colors.indices.map { FillStop(key: $0, placedByCrest: false) },
            nextKey: fill.colors.count, shape: nil)
    }

    // MARK: - Mutators

    /// Runs a gradient straight, as the popover edits every one.
    mutating func straighten() {
        self = (try? CrestCore.answer(OpenedFillDraft(fill: fill))) ?? self
    }

    /// Applies `edit`. A core that cannot answer keeps the draft as it is.
    mutating func apply(_ edit: FillEdit) {
        self = (try? CrestCore.answer(EditedFillDraft(draft: self, edit: edit))) ?? self
    }

    /// Moves the color at `index` to the person's `color`, the rest orbiting
    /// with it when `linked`. The one color of a plain fill has nothing to
    /// move with it, so a drag of it asks the core nothing.
    mutating func move(_ color: BrandColor, at index: Int, linked: Bool) {
        guard fill.colors.indices.contains(index) else { return }
        guard fill.isGradient else {
            fill.colors = [color]
            return
        }
        apply(.moveFillColor(MoveFillColor(key: stops[index].key, color: color, linked: linked)))
    }
}

extension ColorFill {
    // MARK: - Variables

    /// Whether the fill is a gradient rather than one color.
    var isGradient: Bool { colors.count > Self.minimumColors }
    var canAddColor: Bool { colors.count < Self.maximumColors }
}
