import SwiftUI

/// Uses one input policy for pinned tiles and their drop targets.
struct BrowserPinnedTabsDropSection: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let context: BrowserSidebarListContext

    @Environment(\.browserPinnedTabArrangement) private var arrangement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let showsDropZone = showsDropZone
        ZStack {
            if showsDropZone {
                BrowserPinnedTabsDropZone(
                    tileHeight: BrowserSidebarDensity(BrowserDeviceAppearanceStore.shared.tabSize)
                        .pinHeight(touch: false)
                )
                .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
            } else {
                BrowserPinnedTabsGrid(context: context)
            }
        }
        .animation(CrestMotion.dragSource.unlessReducingMotion(reduceMotion), value: showsDropZone)
        .frame(minHeight: bandHeight)
        .contentShape(.rect)
        .browserSidebarReorderSectionIndicator(
            .tabs(placement: .pinned, folderID: nil),
            state: sidebarInteraction.sidebarReorderState
        )
        // On the whole section, not just the empty placeholder: a zone inside
        // one branch vanishes the moment any tab is pinned, and dragging into a
        // populated grid becomes impossible.
        .browserSidebarReorderZone(
            .section(.tabs(placement: .pinned, folderID: nil)),
            state: sidebarInteraction.sidebarReorderState,
            minimumHeight: metrics.sectionEndBandHeight,
            opensForLift: showsDropZone
        )
        .accessibilityHint("Drop a tab here to pin it")
        .environment(\.browserInteractionCapabilities, context.capabilities)
    }

    private var metrics: BrowserSidebarTabListMetrics {
        context.capabilities.tabListMetrics
    }

    /// Whether the Space has no pins and a tab is being carried, so a place
    /// grows in to drop it on. A pointer shell shows nothing of a Space's
    /// pins while it has none; a touch shell keeps its band to aim at.
    private var showsDropZone: Bool {
        !context.capabilities.supportsTouch && !arrangement.showsPlaces && context.space.shownPins.isEmpty
            && sidebarInteraction.carriesTab
    }

    /// The least room the section keeps: none in a pointer shell, where the
    /// drop zone grows in while a tab is carried, and a band in a touch one.
    private var bandHeight: CGFloat {
        context.capabilities.supportsTouch ? metrics.sectionEndBandHeight : 0
    }
}

/// The pinned tabs the core lists, as a grid. It reads only the pinned list
/// and the tabs it names; each tile reads the rest.
private struct BrowserPinnedTabsGrid: View {
    let context: BrowserSidebarListContext

    var body: some View {
        let space = context.space
        PinnedTabGrid(
            tabs: space.shownPins,
            favicons: context.favicons,
            assignment: context.assignment,
            window: context.window,
            select: { runtimeAssignment in
                guard context.isCurrentAndUnlocked else { return }
                context.press(runtimeAssignment.tabID)
            },
            context: context,
            siteThemeAccent: context.pageAccess.siteThemeIconAccent,
            promotionNamespace: context.promotionNamespace(for: .pinned),
            capabilities: context.capabilities
        )
        .modifier(SurfaceToneAppearance())
    }
}

extension BrowserPinnedTabsDropSection: @MainActor Equatable {
    /// The section is equal to one over the same Space and window, as SwiftUI
    /// compares a view's inputs: a page that redraws for anything else leaves
    /// the grid alone.
    static func == (lhs: BrowserPinnedTabsDropSection, rhs: BrowserPinnedTabsDropSection) -> Bool {
        lhs.context == rhs.context
    }
}
