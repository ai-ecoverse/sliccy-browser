import SwiftUI

/// A layout piece's scroll view without the edge effect macOS 26 draws where
/// a scroll view meets the window's toolbar: a piece in the title bar's band
/// lies wholly in that edge, which would lay a backdrop under all of it.
struct BrowserLayoutPlainScrollEdges: ViewModifier {
    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.scrollEdgeEffectHidden(true, for: .all)
        } else {
            content
        }
    }
}
