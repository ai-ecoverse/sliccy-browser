import SwiftUI

/// The macOS content area, and the one place that decides between real columns
/// and the single rounded page surface.
///
/// The branch is `BrowserPageSurfacePresentation`'s rather than this view's, so
/// iPadOS opens and closes its columns on exactly the same conditions. What is
/// left here is macOS's half: which surface draws the answer, and what the
/// pointer may do to it.
struct BrowserRootPageSurface: View, @MainActor Equatable {
    @Environment(\.spaceContentPresentation) private var contentPresentation
    @Environment(\.browserMacWindows) private var windows
    let model: BrowserRootModel
    let space: SpaceModel
    let isSelectedSpace: Bool
    let transientBrowsing: BrowserTransientBrowsingCoordinator
    let tabPromotionNamespace: Namespace.ID
    /// The chords the window's commands show in a Start Page's palette.
    let shortcuts: BrowserShortcutStore?
    var layoutDirection = LayoutDirection.leftToRight

    /// The retained host needs a new root only when its inputs change. The
    /// models publish their own changes directly to the views that read them,
    /// the window's frame among them: the frame views read it from
    /// ``BrowserDeviceAppearanceStore`` themselves, so a border drag never
    /// rebuilds the page inside.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.space === rhs.space
            && lhs.isSelectedSpace == rhs.isSelectedSpace
            && lhs.transientBrowsing === rhs.transientBrowsing
            && lhs.tabPromotionNamespace == rhs.tabPromotionNamespace
            && lhs.shortcuts === rhs.shortcuts && lhs.layoutDirection == rhs.layoutDirection
    }

    /// Whether this Space's pages take input and focus: in the Space the
    /// window shows, once the pager settles there, while no Space manager
    /// covers them.
    private var isInteractive: Bool {
        isSelectedSpace && contentPresentation == .interactive && !model.browser.showsSpaceManager
    }

    /// How the window shows this Space's pages: as the person's, as the
    /// preview the pager draws while the person swipes to or from the Space,
    /// or not at all.
    private var pagePresentation: BrowserPagePresentation {
        if isInteractive { return .presented }
        return contentPresentation == .inactive ? .hidden : .preview
    }

    /// The tab the window shows in this Space.
    private var shownTab: TabStateModel? {
        model.browser.selectedTabID(in: space.id).flatMap { space.shownTab($0) }
    }

    private var surfacePage: BrowserPage? {
        shownTab.flatMap { model.pages.surfacePage(for: $0.id, in: space, accessController: model.spaceAccess) }
    }

    private var previewsStartPage: Bool {
        !isSelectedSpace && model.pages.requiresStartPageOnEntry(to: space)
    }

    private var pageSurfacePresentation: BrowserPageSurfacePresentation {
        if previewsStartPage, !model.spaceAccess.isLocked(space) {
            return .single(space: space, cardTabID: nil)
        }
        return BrowserPageSurfacePresentation(
            space: space,
            isLocked: model.spaceAccess.isLocked(space),
            cards: model.browser.cards(in: space),
            hasEnteredSplitContent:
                isSelectedSpace && model.sidebarInteraction.sidebarReorderState.picture.hasEnteredSplitContent,
            resolvedTarget: isSelectedSpace
                ? model.sidebarInteraction.sidebarReorderState.picture.splitInsertionTarget : nil,
            presentsTrailingPanel: isSelectedSpace && model.extensionSidePanel.panel != nil,
            // A lone page is a row of one card, so a card joining or leaving
            // it, or the address bar moving into the cards, only resizes and
            // moves what is already there.
            presentsCardsInRow: true
        )
    }

    var body: some View {
        let presentation = pageSurfacePresentation
        return surface(presentation)
            // Every edge of the window's frame around this Space's pages moves
            // the window.
            .overlay { BrowserPageFrameTitleBarSurface(docked: model.sidebarDocksBesidePage) }
            .overlay {
                BrowserRootPeekLayer(
                    model: model,
                    transientBrowsing: transientBrowsing,
                    space: space,
                    docked: model.sidebarDocksBesidePage
                )
            }
            // A page of the window whose tab is not on screen asks to share
            // over the page the window shows, or here when it shows none.
            .overlay {
                if isInteractive, !model.spaceAccess.isLocked(space), model.pages.commandPage == nil {
                    BrowserOffScreenShareRequest(pages: model.pages, spaceAccess: model.spaceAccess)
                }
            }
            .environment(\.browserPagePresentationWindowID, model.windowState?.id)
            .environment(\.spaceContentIsInteractive, isInteractive)
            .environment(\.browserPagePresentation, pagePresentation)
            .modifier(BrowserPagesAskForThemselves(model: model))
            .allowsHitTesting(isInteractive)
            .accessibilityHidden(!isInteractive)
            .browserSplitContentDropZone(
                assignment: isSelectedSpace ? presentation.dropAssignment : nil,
                state: model.sidebarInteraction.sidebarReorderState
            )
            // The window's own focus is read only where a page takes focus
            // back, so the window gaining or losing it never re-renders the
            // Space's pages.
            .environment(
                \.browserWebFocusRestorationGate,
                BrowserWebFocusRestorationGate(browserChromeOwnsFocus: !isInteractive, pageChromeOwnsFocus: false)
            )
            .environment(\.browserWebFocusWindow, model)
    }

    @ViewBuilder
    private func surface(
        _ presentation: BrowserPageSurfacePresentation
    ) -> some View {
        if case .columns(let space, let members, let placeholderIndex) =
            presentation
        {
            BrowserSplitPageSurface(
                model: model,
                space: space,
                members: members,
                placeholderIndex: placeholderIndex,
                tabPromotionNamespace: tabPromotionNamespace,
                shortcuts: shortcuts
            )
        } else {
            BrowserRootDetailSurface(
                adjoinsLeadingSidebar: model.sidebarDocksBesidePage,
                usesBorderlessFrame: BrowserDeviceAppearanceStore.shared.isBorderless,
                isStartPage: previewsStartPage || shownTab?.surface == .startPage,
                hasActivePage: surfacePage != nil,
                completedNavigationCount: surfacePage?.completedNavigationCount ?? 0,
                hasSelectedSpace: true,
                handleWebContentInteraction: model.chrome.handleWebContentInteraction,
                content: Group {
                    if model.spaceAccess.isLocked(space) {
                        BrowserSpaceAccessView(
                            space: space,
                            spaces: model.browser.availableSpaces,
                            accessController: model.spaceAccess,
                            selectSpace: { assignment in
                                guard
                                    let candidate = model.browser.unlockedSpace(
                                        matching: assignment, accessController: model.spaceAccess)
                                else { return }
                                model.browser.selectSpace(candidate.id)
                            },
                            presentation: .contentOverlay
                        )
                        .background {
                            LockedSpacePagePreview(
                                space: space, cards: model.browser.cards(in: space), pages: model.pages)
                        }
                    } else {
                        BrowserDetailView(
                            presentation: presentation,
                            browser: model.browser,
                            pages: model.pages,
                            spaceAccess: model.spaceAccess,
                            tabPromotionNamespace: tabPromotionNamespace,
                            chrome: model.chrome,
                            makeCommands: {
                                model.paletteRegistry(
                                    windows: windows, layoutDirection: layoutDirection, shortcuts: shortcuts)
                            },
                            previewsStartPage: previewsStartPage
                        )
                    }
                }
            )
            // The lone tab on show is a card as far as a drag is concerned: it
            // is what a dropped tab would join, and the side of it the pointer
            // is on is which side of it the new card lands.
            .browserSplitDropCardFrame(
                tabID: isSelectedSpace ? presentation.singleCardTabID : nil,
                assignment: isSelectedSpace ? presentation.dropAssignment : nil,
                state: model.sidebarInteraction.sidebarReorderState
            )
        }
    }
}

/// Tells a window's pages whether they ask for themselves, reading the
/// layout's plan here so the pages stay as they are while the window resizes.
private struct BrowserPagesAskForThemselves: ViewModifier {
    let model: BrowserRootModel

    func body(content: Content) -> some View {
        content.environment(\.pagesAskForThemselves, model.windowPlan.pagesAskForThemselves)
    }
}
