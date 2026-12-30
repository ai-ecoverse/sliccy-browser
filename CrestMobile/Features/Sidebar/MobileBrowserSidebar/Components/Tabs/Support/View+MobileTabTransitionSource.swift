import SwiftUI

extension View {
    /// Registers this row as the source of the system's navigation zoom.
    ///
    /// Only that. The matched-geometry end of a promotion is the shared row's to
    /// decide — `BrowserInteractionCapabilities.usesMatchedGeometryPromotionDestination`
    /// — and this seam supplying it too is what gave one identity two anchors on
    /// the placements that have no native zoom.
    ///
    /// The zoom moves a picture cut to the source's bounds, so what a row draws
    /// past its own, such as a selected tab's glow, has its room in `outset`.
    /// The row keeps its place.
    @ViewBuilder
    func mobileTabTransitionSource(
        id: String,
        in namespace: Namespace.ID?,
        usesNativeNavigationTransition: Bool,
        isEnabled: Bool,
        outset: CGFloat = 0
    ) -> some View {
        if let namespace, isEnabled, usesNativeNavigationTransition {
            padding(outset)
                .matchedTransitionSource(id: id, in: namespace)
                .padding(-outset)
        } else {
            self
        }
    }
}
