import SwiftUI

/// The window these settings change: the sidebar in full, and beside it as much
/// page as the crop has room for.
///
/// The sidebar is the shipping one at the sidebar's real width, and the page
/// takes every remaining point the way it does in a window. When the column is
/// shorter than the sidebar's contents, or too narrow for the sidebar and a
/// readable page edge, the whole window scales down uniformly so all of it
/// stays in view; given room, it returns to real size and the page
/// and atmosphere fill the rest. Moving the sidebar to the other edge slides it
/// across the crop, with the page giving way underneath, as the window does.
struct BrowserLookAndFeelSidebarCrop: View {
    /// The width a real window gives the sidebar.
    static let sidebarWidth = BrowserChromeLayout.sidebarIdealWidth

    var space: BrowserSpaceAppearance?

    private var pageZoom = BrowserDefaultPageZoomStore.shared
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The sidebar's natural height, measured before any scaling.
    @State private var sidebarContentHeight: CGFloat = 0

    // Swift versions before 6.4 make the synthesized initializer private because of pageZoom.
    init(space: BrowserSpaceAppearance? = nil) {
        self.space = space
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = Self.scale(fitting: sidebarContentHeight, in: geometry.size)
            let designWidth = geometry.size.width / scale
            let designHeight = max(sidebarContentHeight, geometry.size.height / scale)
            window(width: designWidth, height: designHeight, scale: scale)
                .frame(width: designWidth, height: designHeight)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .clipShape(.rect(cornerRadius: BrowserLookAndFeelPreviewMetrics.cardCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: BrowserLookAndFeelPreviewMetrics.cardCornerRadius, style: .continuous)
                .strokeBorder(.primary.opacity(CrestOpacity.border))
        }
        .environment(\.colorScheme, look.paint.colorScheme(over: colorScheme))
        .animation(
            CrestMotion.collection.unlessReducingMotion(reduceMotion),
            value: BrowserDeviceAppearanceStore.shared.sidebarOnRight
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Browser window preview")
        .accessibilityValue(Text(stateDescription))
    }

    /// How far the window shrinks so the sidebar's contents fit the column's
    /// height, and the sidebar and a page edge fit its width. It never grows past
    /// real size.
    ///
    /// The sidebar keeps its real width at every scale. Were its width to follow
    /// the scale, its contents would wrap to a new height, which sets the scale
    /// again, and the crop could lay itself out without end.
    static func scale(fitting contentHeight: CGFloat, in size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        let widthScale = size.width / (sidebarWidth + BrowserLookAndFeelPreviewMetrics.pageMinimumWidth)
        let heightScale = contentHeight > 0 ? size.height / contentHeight : 1
        return min(1, widthScale, heightScale)
    }

    private func window(width: CGFloat, height: CGFloat, scale: CGFloat) -> some View {
        ZStack(alignment: edge == .leading ? .topLeading : .topTrailing) {
            HStack(spacing: 0) {
                Color.clear.frame(width: edge == .leading ? Self.sidebarWidth : 0)
                page(scale: scale)
                Color.clear.frame(width: edge == .trailing ? Self.sidebarWidth : 0)
            }
            sidebar
                .frame(width: Self.sidebarWidth)
                .background {
                    travellingAtmosphere(cropWidth: width)
                }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .background {
            BrowserSpaceBannerBackground(look: look)
        }
    }

    /// Hugs its own height, as the shipping sidebar does above its empty space,
    /// so folders and tabs are drawn at the size they really are — and reports
    /// that height so the crop knows how far to scale.
    private var sidebar: some View {
        VStack(spacing: CrestSpacing.small) {
            BrowserLookAndFeelAddressPreview(space: space, showsBackground: false)
                .padding(.horizontal, CrestSpacing.small)
            BrowserSidebarCustomizationPreview(space: space, showsBackground: false)
        }
        .padding(.top, CrestSpacing.medium)
        .padding(.bottom, CrestSpacing.large)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { newHeight in
            if abs(sidebarContentHeight - newHeight) > 0.5 {
                sidebarContentHeight = newHeight
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// The sidebar's own slice of the atmosphere, so it slides as a solid panel
    /// instead of its tabs drifting over the page.
    ///
    /// It is the whole crop's atmosphere, drawn at the crop's size and shifted
    /// by the sidebar's position, so at rest it lines up with the background
    /// behind it to the pixel; while the sidebar travels, the shift animates
    /// with it and the panel stays opaque.
    private func travellingAtmosphere(cropWidth: CGFloat) -> some View {
        BrowserSpaceBannerBackground(look: look)
            .frame(width: cropWidth)
            .offset(x: edge == .leading ? 0 : -(cropWidth - Self.sidebarWidth))
            .frame(width: Self.sidebarWidth, alignment: .leading)
            .clipped()
    }

    private func page(scale: CGFloat) -> some View {
        let appearance = pageAppearance(scale: scale)
        return BrowserRootContentSurface(
            cornerRadius: appearance.pageCornerRadius,
            seamWidth: appearance.seamWidth,
            frameInsets: appearance.pageInsets(docked: true, direction: layoutDirection),
            usesTransparentInnerSurface: false,
            showsBoundary: !appearance.borderless
        ) {
            VStack(spacing: 0) {
                BrowserSettingsPagePreview(zoom: BrowserLookAndFeelPreviewMetrics.pageZoom * pageZoom.defaultZoom)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(CrestBrandPalette.paper)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private var appearance: BrowserChromeAppearance {
        .device(windowCornerRadius: nil)
    }

    /// The crop's own corner is the window corner its page follows, so a framed
    /// page stays concentric with it on every device. The crop is clipped after
    /// the window is scaled, so in the window's units that corner is rounder by
    /// the same factor.
    private func pageAppearance(scale: CGFloat) -> BrowserChromeAppearance {
        var appearance = self.appearance
        appearance.windowCornerRadius = BrowserLookAndFeelPreviewMetrics.cardCornerRadius / scale
        return appearance
    }

    private var edge: HorizontalEdge { appearance.sidebarEdge(in: layoutDirection) }

    private var look: PaintedLook {
        space?.look ?? SpaceHouse.crest.look.painted
    }

    private var stateDescription: String {
        let side =
            appearance.sidebarOnRight
            ? String(localized: "Sidebar on right") : String(localized: "Sidebar on left")
        let frame =
            appearance.borderless ? String(localized: "Borderless") : String(localized: "Bordered")
        return "\(side), \(frame)"
    }
}
