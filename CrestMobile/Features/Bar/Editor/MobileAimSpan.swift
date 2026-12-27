import CoreGraphics

/// How far something reaches along the run it stands in, which is what a
/// carried piece passes on its way.
struct MobileAimSpan {
    // MARK: - Variables

    private let middle: CGFloat
    private let length: CGFloat

    // MARK: - Initializers

    /// What `frame` takes of a run that goes across, or of one that goes down.
    init(_ frame: CGRect, isAcross: Bool) {
        middle = isAcross ? frame.midX : frame.midY
        length = isAcross ? frame.width : frame.height
    }

    // MARK: - Actions

    /// Where a carried piece passes this one. A piece `lifted` out of the same
    /// run leaves its place free and this one closes up into it, so the piece
    /// passes halfway there and never has to go further than its next place.
    func boundary(for lifted: MobileAimSpan?) -> CGFloat {
        guard let lifted, lifted.middle != middle else { return middle }
        let closing = min(length, lifted.length) / 2
        return lifted.middle < middle ? middle - closing : middle + closing
    }
}
