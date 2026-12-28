import SwiftUI

extension LayoutDirection {
    // MARK: - Actions - Chrome

    func sidebarResizeDelta(_ translation: CGFloat) -> CGFloat {
        semanticHorizontalTranslation(translation)
    }

    /// How far a pointer or finger that moved `translation` from the left
    /// went towards the trailing edge. An offset needs none of this: SwiftUI
    /// mirrors it already.
    func semanticHorizontalTranslation(_ translation: CGFloat) -> CGFloat {
        self == .leftToRight ? translation : -translation
    }

    func isLeadingEdgeReveal(_ translation: CGSize) -> Bool {
        let inwardDistance = semanticHorizontalTranslation(translation.width)
        return inwardDistance > 45
            && abs(translation.width) > abs(translation.height)
    }
}
