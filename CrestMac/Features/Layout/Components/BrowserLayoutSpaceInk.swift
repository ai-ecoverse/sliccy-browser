import SwiftUI

/// The ink of the Space a side shows over a line of its own pieces, blended
/// between two Spaces as a swipe moves between them, while `isOn`.
struct BrowserLayoutSpaceInk: ViewModifier {
    // MARK: - Variables

    let context: BrowserLayoutPieceContext
    let isOn: Bool

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        if isOn {
            content.modifier(
                SpaceForegroundBlend(
                    spaces: context.sidebar.availableSpaces, selectedSpaceID: context.model.browser.selectedSpaceID))
        } else {
            content
        }
    }
}
