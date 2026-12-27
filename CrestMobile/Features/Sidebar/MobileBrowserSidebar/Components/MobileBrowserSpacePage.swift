import SwiftUI

/// One Space's sidebar on the compact shell: the pinned grid, the Space header,
/// and the scrolling tab list.
///
/// Everything here is composition and binding. The sections and the list are the
/// shared ones; what this shell adds is its own scrolling chrome, the drop feed
/// that covers the whole sidebar, and the page-facing closures only a single
/// compact page can answer.
struct MobileBrowserSpacePage: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    let space: SpaceModel
    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let capabilities: BrowserInteractionCapabilities
    let tabPromotionNamespace: Namespace.ID
    let selectTab: (UUID) -> Void
    let openNewTab: () -> Void
    let showHistory: () -> Void
    let showPasswords: () -> Void
    let showSettings: () -> Void
    let closePrivateBrowsing: () -> Void
    let compactPageIsFullyPresented: Bool
    /// Whether the person sees this sidebar's tab list now, for the list to
    /// follow the selected tab only then. The strip also builds the Spaces on
    /// either side, whose lists are not the one the window shows.
    let listIsOnScreen: Bool

    @Environment(\.openWindow) private var openWindow
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mobileSideArrangement) private var arrangement
    @Environment(\.mobileFoldShowsCards) private var foldShowsCards
    /// Keeps the list with the shown tab, and moves the Space's selection
    /// between its rows, its pinned tabs and the list's edge.
    @State private var follower = MobileSidebarListFollower()
    /// Whether rows have scrolled under the Space's name.
    @State private var listRunsUnderHead = false

    var body: some View {
        if let listContext {
            content(listContext)
        }
    }

    /// How the list shows the open tabs: in the look the person chose, or in a
    /// grid while they stand on their own half of a folded iPhone Duo.
    private var openTabsLook: OpenTabsLook {
        foldShowsCards ? .grid : BrowserDeviceAppearanceStore.shared.openTabsLook
    }

    /// Whether the window is being arranged, when each piece stands on a well of
    /// its own, off the side's edges and the pieces over and under it.
    private var isArranging: Bool { arrangement?.pieces.isArranging == true }

    /// How far a well stands off the side's edges.
    private var wellInset: CGFloat { isArranging ? MobileLayoutSideLines.inset : 0 }

    private func content(_ listContext: BrowserSidebarListContext) -> some View {
        lines(listContext)
            // With what the head keeps under it, the first line stands as far from
            // the head as the lines do from each other.
            .padding(.top, isArranging ? MobileLayoutSideLines.lineSpacing - CrestSpacing.extraSmall : 0)
            .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: listContext.isPicking)
            .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: isArranging)
            .background {
                MobileTabPickReconciler(context: listContext, reorderState: sidebarInteraction.sidebarReorderState)
            }
            // Behind the whole page, so the selection crosses the header without
            // the list's clip or any icon or title over it moving.
            .background {
                MobileSidebarSelectionGlideLayer(
                    context: listContext, selection: follower.selection, isCovered: compactPageIsFullyPresented)
            }
            .environment(\.browserSidebarSelectionGlide, follower.glide)
            .environment(\.openTabsLook, openTabsLook)
            .modifier(
                MobileBrowserReorderDropFeed(
                    browser: browser,
                    spaceAccess: spaceAccess
                )
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(
                BrowserSpaceAccessibilityID.sidebar(space.id)
            )
            .accessibilityLabel("\(space.settings.name) Space sidebar")
    }

    /// What the page stands on its side, from top to bottom. The list scrolls
    /// under all that stands over and under it, except while the window is
    /// being arranged, when each piece keeps to its well.
    @ViewBuilder private func lines(_ listContext: BrowserSidebarListContext) -> some View {
        if let arrangement {
            let lines = arrangement.bodyLines
            if !isArranging, let list = lines.firstIndex(where: \.holdsOpenTabs),
                lines[list].line.isWhole(of: arrangement.grid.count)
            {
                tabList(listContext)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(lines[..<list]) { line($0.line, of: arrangement, in: listContext) }
                            header(listContext)
                                .modifier(MobileSaveDropPlace(space: space))
                                .modifier(MobileListHeadBlur(isOverRows: listRunsUnderHead))
                        }
                        .modifier(MobileListCover())
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(lines[(list + 1)...]) { line($0.line, of: arrangement, in: listContext) }
                        }
                        .modifier(MobileListCover())
                    }
            } else {
                VStack(spacing: isArranging ? MobileLayoutSideLines.lineSpacing : 0) {
                    ForEach(lines) { line($0.line, of: arrangement, in: listContext) }
                    // The list fills its side. One without it keeps its lines
                    // at the top.
                    if !arrangement.holdsOpenTabs { Spacer(minLength: 0) }
                }
            }
        } else {
            tabList(listContext)
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        pinnedTabs(listContext)
                        header(listContext)
                            .modifier(MobileSaveDropPlace(space: space))
                            .modifier(MobileListHeadBlur(isOverRows: listRunsUnderHead))
                    }
                    .modifier(MobileListCover())
                }
        }
    }

    /// One line of a layout of the window's own that pages with the Space.
    private func line(
        _ line: BrowserLayoutLine, of arrangement: MobileSideArrangement, in listContext: BrowserSidebarListContext
    ) -> some View {
        MobileLayoutLineView(
            line: line, isRail: false, grid: arrangement.grid, context: arrangement.pieces
        ) { itemView($0, sharesLine: line.places.count > 1, of: arrangement, in: listContext) }
    }

    /// What stands on such a line: the Space's tabs, its pinned tabs, or what
    /// else a person stood between them.
    @ViewBuilder
    private func itemView(
        _ item: LayoutItem, sharesLine isShared: Bool, of arrangement: MobileSideArrangement,
        in listContext: BrowserSidebarListContext
    ) -> some View {
        let editing = arrangement.pieces.model.windowLayout.editing
        if let piece = item.pieces.first(where: { $0.kind == .openTabs }) {
            VStack(spacing: 0) {
                header(listContext)
                    .modifier(MobileSaveDropPlace(space: space))
                tabList(listContext)
            }
            .modifier(MobileLayoutPieceEditing(piece: piece, session: editing, space: space))
            .padding(.horizontal, wellInset)
        } else if case .layoutPiece(let piece) = item, piece.kind == .pinnedTabs {
            let rows = arrangement.pieces.sizing(of: piece)?.tileRows
            Group {
                // The editor keeps a place for them while a Space has none,
                // or as many as a person made room for.
                if space.shownPins.isEmpty, isArranging, rows == nil {
                    MobileLayoutStandIn(piece: piece)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    pinnedTabs(
                        listContext, inset: isArranging && isShared ? MobileLayoutSideLines.sharedWellInset : nil
                    )
                    .environment(
                        \.browserPinnedTabArrangement,
                        BrowserPinnedTabArrangement(holds: rows, showsPlaces: isArranging))
                }
            }
            .modifier(MobileLayoutPieceEditing(piece: piece, session: editing, space: space))
            .padding(.horizontal, wellInset)
        } else {
            MobileLayoutSideLine(item: item, isRail: false, context: arrangement.pieces.of(space))
                .padding(.vertical, isArranging ? 0 : CrestSpacing.extraSmall)
        }
    }

    /// The Space's pinned tabs, `inset` off either side, or as far as the
    /// sidebar's layers stand.
    private func pinnedTabs(_ listContext: BrowserSidebarListContext, inset: CGFloat? = nil) -> some View {
        let (sharesPinsBefore, sharesPinsAfter) = (sharesPins(with: -1), sharesPins(with: 1))
        let layoutDirection = layoutDirection
        // The bounded pinned grid keeps its intrinsic height. Compressing
        // its wrapper when the keyboard appears lets fixed-height tiles
        // overflow upward into the Space picker.
        return BrowserPinnedTabsDropSection(context: listContext)
            .equatable()
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, inset ?? BrowserSidebarMetrics.layerInset)
            .padding(.vertical, 10)
            // The pinned tabs a neighbouring Space shows too stay still
            // while the strip pages to it, and one of the two draws them.
            // The pager's own scroll offset moves them, with no update.
            // Frames are physical and offsets follow the layout
            // direction, so the offset is read along the reading order.
            .visualEffect { content, proxy in
                let offset = layoutDirection.semanticHorizontalTranslation(
                    proxy.frame(in: .scrollView(axis: .horizontal)).minX)
                let held = offset < 0 ? sharesPinsAfter : offset > 0 && sharesPinsBefore
                return
                    content
                    .offset(x: held ? -offset : 0)
                    .opacity(held && abs(offset) > proxy.size.width / 2 ? 0 : 1)
            }
    }

    /// The list of the Space's tabs, without its name.
    private func tabList(_ listContext: BrowserSidebarListContext) -> some View {
        MobileBrowserSpaceTabListScroll(
            context: listContext,
            follower: follower,
            listIsOnScreen: listIsOnScreen,
            endsWithSection: isArranging,
            openNewTab: openNewTab,
            runsUnderHead: $listRunsUnderHead
        ) {
            BrowserSidebarTabList(context: listContext, openNewTab: openNewTabIfAvailable)
                .equatable()
        }
    }

    /// The Space's name and menu, or what stands there while its rows are
    /// picked.
    private func header(_ listContext: BrowserSidebarListContext) -> some View {
        BrowserSpaceHeader(
            space: space,
            isPrivateBrowsing: browser.isPrivateBrowsing,
            isSavedTabsExpanded: savedTabsExpansionBinding,
            capabilities: capabilities,
            actions: BrowserSpaceHeaderActions(
                openNewTab: openNewTab,
                reopenClosedTab: { if let tabID = tabActions.reopenClosedTab() { selectTab(tabID) } },
                canReopenClosedTab: { tabActions.canReopenClosedTab },
                selectTabs: capabilities.picksByTapping ? { selectTabs() } : nil,
                openNewWindow: { openWindow(value: MobileWindowRequest()) },
                createFolder: beginCreatingFolder,
                collapseAllFolders: { _ = tabActions.collapseAllFolders() },
                canCollapseAllFolders: { tabActions.canCollapseAllFolders },
                tidyOpenTabs: { tabActions.startTidying() },
                canTidyOpenTabs: { tabActions.canTidy },
                showHistory: showHistory,
                showPasswords: showPasswords,
                closePrivateBrowsing: closePrivateBrowsing,
                showSettings: showSettings,
                clearOtherTabs: { _ = tabActions.clearCurrentTabs(keepingShownTab: true) },
                clearAllTabs: { _ = tabActions.clearCurrentTabs(keepingShownTab: false) }
            ),
            picking: picking(listContext)
        )
    }

    /// The Space and this window as the read model keeps them, and what the
    /// rows act through. Every section anchors its rows' pages here.
    private var listContext: BrowserSidebarListContext? {
        BrowserSidebarListContext(
            of: space, browser: browser, pages: pages, spaceAccess: spaceAccess, capabilities: capabilities,
            reorderState: sidebarInteraction.sidebarReorderState, promotionNamespace: tabPromotionNamespace,
            selectTab: selectTab)
    }

    /// Whether the Space `offset` places along the strip shows the same
    /// pinned tabs as this one, its group sharing them.
    private func sharesPins(with offset: Int) -> Bool {
        let spaces = browser.availableSpaces
        guard let index = spaces.firstIndex(where: { $0.id == space.id }), spaces.indices.contains(index + offset)
        else { return false }
        return spaces[index + offset].pinSource.id == space.pinSource.id
    }

    private var tabActions: BrowserSidebarTabActions {
        BrowserSidebarTabActions(
            assignment: assignment,
            browser: browser, reorderState: sidebarInteraction.sidebarReorderState,
            pages: pages,
            spaceAccess: spaceAccess
        )
    }

    private func openNewTabIfAvailable() {
        guard isCurrentAndUnlocked else { return }
        openNewTab()
    }

    private func beginCreatingFolder() {
        guard isCurrentAndUnlocked,
            let folderID = browser.addFolder(matching: assignment)
        else { return }
        browser.setSavedTabsExpanded(true, matching: assignment)
        sidebarInteraction.editingFolderRequest = BrowserFolderRuntimeAssignment(
            folderID: folderID,
            spaceID: assignment.spaceID,
            profileID: assignment.profileID
        )
    }

    private func selectTabs() {
        guard isCurrentAndUnlocked else { return }
        BrowserSidebarPicks.begin(in: browser)
    }

    /// What the header says and does while this Space's rows are picked, or nil
    /// while they open.
    private func picking(_ listContext: BrowserSidebarListContext) -> BrowserSpaceHeaderPicking? {
        guard listContext.isPicking else { return nil }
        return BrowserSpaceHeaderPicking(
            picks: { BrowserSidebarPicks.bar(in: listContext) },
            allArePicked: { BrowserSidebarPicks.openTabsArePicked(in: listContext) },
            toggleAll: { BrowserSidebarPicks.toggleOpenTabs(in: listContext) },
            done: { [browser] in browser.tabMultiSelection.clear() })
    }

    private var savedTabsExpansionBinding: Binding<Bool> {
        Binding {
            browser.spaceModel(matching: assignment)?.settings.isSavedTabsExpanded ?? true
        } set: { isExpanded in
            guard isCurrentAndUnlocked else { return }
            browser.setSavedTabsExpanded(isExpanded, matching: assignment)
        }
    }

    private var assignment: BrowserSpaceRuntimeAssignment {
        BrowserSpaceRuntimeAssignment(space: space)
    }

    private var isCurrentAndUnlocked: Bool {
        browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil
    }
}
