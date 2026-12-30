import SwiftUI

struct PinnedTabInteractionSurface: ViewModifier {
    // MARK: - Variables

    let tabID: UUID
    /// The colors the pin's favicon is seen in, once read from its image.
    let palette: FaviconPalette?
    let siteTheme: TabIconAccent?
    /// Whether the tile draws the selection itself.
    let isSelected: Bool
    let isHovering: Bool
    var isMultiSelected = false
    /// The accent of the Space the tile belongs to, where no page of a Space
    /// holds it.
    var ownAccent: BrandColor? = nil
    /// The tab's page, whose statuses dress the tile while they last.
    var statusSource: BrowserTabStatusSource? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpacePresentation) private var presentation
    @Environment(\.browserPinnedTileZoom) private var zoom
    @Environment(\.browserPinnedTabArrangement) private var arrangement

    #if os(macOS)
        @Environment(\.browserSidebarSelectionStage) private var stage
        @Environment(BrowserSidebarInteractionState.self) private var interaction: BrowserSidebarInteractionState?
    #endif

    // MARK: - Body

    func body(content: Content) -> some View {
        content
            .background {
                BrowserTabStatusSurfaces(
                    tab: statusSource,
                    style: BrowserTabStatusSurfaceStyle(
                        accent: selectionAccent,
                        cornerRadius: arrangement.run?.cornerRadius ?? BrowserSidebarMetrics.layerCornerRadius(),
                        barOpacity: CrestOpacity.prominentStatusSurface)
                )
            }
            #if os(macOS)
                .onChange(of: resolvedAccent, initial: true) { _, accent in
                    stage?.recordAccent(accent, of: tabID)
                }
                // The selection a list moves to the tile lands in its shape.
                .onChange(of: arrangement.run?.cornerRadius, initial: true) { _, cornerRadius in
                    stage?.recordCornerRadius(cornerRadius, of: tabID)
                }
                // A line of pins takes its list's stage once the list leads
                // them, which hears what the tile wears from then on.
                .onChange(of: stage.map(ObjectIdentifier.init)) {
                    stage?.recordAccent(resolvedAccent, of: tabID)
                    stage?.recordCornerRadius(arrangement.run?.cornerRadius, of: tabID)
                }
            #else
                .background { BrowserSidebarTileUnderlay(tabID: tabID, accent: resolvedAccent) }
            #endif
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: appearance, accent: resolvedAccent,
                    isPinned: true, isSelected: isSelected, isHovering: isHovering,
                    selectionEmphasis: isMultiSelected, zoom: zoom, cornerRadius: arrangement.run?.cornerRadius,
                    sidebarPin: sidebarPin)
            )
            .animation(CrestMotion.palette.unlessReducingMotion(reduceMotion), value: resolvedAccent)
    }

    // MARK: - Actions - Accent

    /// A lifted tile takes its background with it.
    private var sidebarPin: UUID? {
        #if os(macOS)
            if stage != nil, interaction?.sidebarReorderState.isDragging != true { return tabID }
        #endif
        return nil
    }

    private var accent: TabIconAccent? {
        siteTheme?.ring ?? palette?.ring
    }

    private var resolvedAccent: Color {
        appearance.usesWebsitePinColor ? (accent?.color ?? selectionAccent) : selectionAccent
    }

    private var selectionAccent: Color {
        (appearance.color ?? presentation?.accent ?? ownAccent ?? SpaceBranding.fallbackColor).color
    }

    private var appearance: TabAppearanceModel { BrowserDeviceAppearanceStore.shared.tabs }
}
