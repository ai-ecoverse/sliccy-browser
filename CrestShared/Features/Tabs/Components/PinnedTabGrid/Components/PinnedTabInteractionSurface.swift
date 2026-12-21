import SwiftUI

struct PinnedTabInteractionSurface: ViewModifier {
    // MARK: - Variables

    let tabID: UUID
    /// The colors the pin's favicon is seen in, once read from its image.
    let palette: BrowserFaviconPalette?
    let siteTheme: BrowserTabIconAccent?
    /// Whether the tile draws the selection itself.
    let isSelected: Bool
    let isHovering: Bool
    var isMultiSelected = false
    var branding: SpaceBranding? = nil
    /// The tab's page, whose statuses dress the tile while they last.
    var statusSource: BrowserTabStatusSource? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpacePresentation) private var presentation
    @Environment(\.browserPinnedTileZoom) private var zoom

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
                        accent: selectionAccent, cornerRadius: BrowserSidebarMetrics.layerCornerRadius(),
                        barOpacity: CrestOpacity.prominentStatusSurface)
                )
            }
            #if os(macOS)
                .onChange(of: resolvedAccent, initial: true) { _, accent in
                    stage?.recordAccent(accent, of: tabID)
                }
            #else
                .background { BrowserSidebarTileUnderlay(tabID: tabID, accent: resolvedAccent) }
            #endif
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: appearance, accent: resolvedAccent,
                    isPinned: true, isSelected: isSelected, isHovering: isHovering,
                    selectionEmphasis: isMultiSelected, zoom: zoom, sidebarPin: sidebarPin)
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

    private var accent: BrowserTabIconAccent? {
        siteTheme?.preferring(extracted: palette?.primary.iconAccent) ?? palette?.primary.iconAccent
    }

    private var resolvedAccent: Color {
        appearance.usesWebsitePinColor ? (accent?.color ?? selectionAccent) : selectionAccent
    }

    private var selectionAccent: Color {
        (appearance.color ?? (presentation?.branding ?? branding)?.primaryColor ?? SpaceBranding.fallbackColor).color
    }

    private var appearance: BrowserTabAppearance { BrowserDeviceAppearanceStore.shared.tabs }
}
