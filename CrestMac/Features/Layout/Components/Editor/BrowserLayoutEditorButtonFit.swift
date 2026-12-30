import SwiftUI

/// Keeps a button's icon, and the mark of one that hides, inside the room the
/// button has in the layout editor, which narrows a crowded row's pieces
/// where a window folds them into More: with less room than they need, the
/// button draws smaller, whole.
struct BrowserLayoutEditorButtonFit: ViewModifier {
    // MARK: - Static Variables

    /// How wide a button's icon needs its room, and with the mark beside it,
    /// where the button is too low for the mark to stand under the icon.
    private static let iconWidth: CGFloat = 18
    private static let markedWidth: CGFloat = 34
    /// The smallest a button draws, so one with no room at all still has a
    /// size.
    private static let leastScale: CGFloat = 0.1

    // MARK: - Variables

    /// The room the button has.
    let size: CGSize
    /// Whether it wears the mark.
    let hides: Bool
    /// How much smaller it draws.
    let scale: CGFloat

    // MARK: - Actions - Measuring

    /// How much smaller a button `size` large draws, one that `hides` with
    /// its mark.
    static func scale(of size: CGSize, hides: Bool) -> CGFloat {
        let needed = hides && size.height < BrowserLayoutPlan.unit ? markedWidth : iconWidth
        return min(1, max(leastScale, size.width / needed))
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .frame(width: size.width / scale, height: size.height / scale)
            .modifier(BrowserLayoutEditorHidingMark(isOn: hides))
            .scaleEffect(scale)
            .frame(width: size.width, height: size.height)
    }
}
