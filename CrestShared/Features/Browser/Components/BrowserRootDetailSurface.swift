import SwiftUI

/// The single-surface half of a content area's branch: one page inside the root
/// frame, wherever the branch did not open a row of cards.
///
/// It exists so the two shells cannot assemble that frame differently. Every
/// argument `BrowserRootContentSurface` takes is a decision — the corner radius,
/// the brand seam, the page insets, whether the interior shows the Space's
/// atmosphere through it — and all of them belong to the page surface rather
/// than to a platform. The tap that stands the utility fan down rides along
/// because it is a property of the surface, not of what is drawn in it.
///
/// A borderless frame is the compact shell's placement, where the page runs to
/// the device edges and there is no frame left to draw. A page that stands
/// beside other chrome without one still rounds its corners by
/// `browserBorderlessPageCornerRadius`.
struct BrowserRootDetailSurface<Content: View>: View {
    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.browserSidebarEdge) private var sidebarEdge
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserBorderlessPageCornerRadius) private var borderlessCornerRadius
    let adjoinsLeadingSidebar: Bool
    let usesBorderlessFrame: Bool
    let isStartPage: Bool
    let hasActivePage: Bool
    let completedNavigationCount: Int
    let hasSelectedSpace: Bool
    let handleWebContentInteraction: () -> Void
    /// The frame around the page, from the insets the window's border gives
    /// it. A shell that stands pages off its display's corners adjusts them;
    /// it hands over how rather than the result, so the frame is worked out
    /// here and a drag of the border never rebuilds the page inside.
    var frameInsets: (EdgeInsets) -> EdgeInsets = { $0 }
    let content: Content

    /// GPU-composited vertical offset used when the page's top changes so the
    /// page card glides smoothly without resizing its full-window compositing
    /// group, shadow mask, and content subtree on every animation frame.
    @State private var topSectionSlideOffset: CGFloat = 0
    /// What glides the page instead, where its host moves it outside SwiftUI.
    @Environment(\.browserPageTopGlide) private var topGlide

    private var appearance: BrowserChromeAppearance { .device(windowCornerRadius: windowCornerRadius) }

    var body: some View {
        let insets =
            usesBorderlessFrame
            ? EdgeInsets()
            : frameInsets(
                appearance.pageInsets(docked: adjoinsLeadingSidebar, at: sidebarEdge, direction: layoutDirection))
        let effectiveTop = insets.top
        return BrowserRootContentSurface(
            cornerRadius: usesBorderlessFrame
                ? borderlessCornerRadius
                : appearance.framedPageCornerRadius,
            seamWidth: usesBorderlessFrame
                ? 0
                : appearance.seamWidth,
            frameInsets: insets,
            usesTransparentInnerSurface:
                BrowserPageSurfacePresentation.usesTransparentInnerSurface(
                    isStartPage: isStartPage,
                    hasActivePage: hasActivePage,
                    completedNavigationCount: completedNavigationCount
                ),
            showsFallbackBorder: !hasSelectedSpace,
            showsBoundary: !usesBorderlessFrame
        ) {
            content
        }
        .offset(y: topSectionSlideOffset)
        .clipped()
        .onChange(of: effectiveTop) { oldTop, newTop in
            let delta = oldTop - newTop
            guard abs(delta) > 0.5, !reduceMotion else {
                topSectionSlideOffset = 0
                return
            }
            if let topGlide {
                topGlide.glide(from: delta, along: CrestMotion.chromeSpring)
                return
            }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                topSectionSlideOffset = delta
            }
            withAnimation(CrestMotion.chrome) {
                topSectionSlideOffset = 0
            }
        }
        .modifier(BrowserPlatformObservedTapModifier { handleWebContentInteraction() })
    }
}

extension EnvironmentValues {
    /// The corner radius of a page with no frame round it: none where it runs
    /// to the window's own edges.
    @Entry var browserBorderlessPageCornerRadius: CGFloat = 0
}
