import SwiftUI

/// One pinned tab's tile in the grid.
///
/// It reads its own tab, whether its window shows it, whether it is selected
/// for tab actions and whether it holds a page, so a change to any of them
/// redraws this tile and no other.
struct PinnedTabTile: View {
    let tab: TabStateModel
    let grid: PinnedTabGrid
    let reorder: BrowserSidebarReorderContext?
    @Binding var iconRequest: BrowserTabRuntimeAssignment?
    let renameTab: () -> Void

    /// The saved address the tile's menu asked to edit, or nil.
    @State private var addressEdit: BrowserSavedAddressEditPopover.Request?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserSpaceContentIsLocked) private var isLocked
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    private var context: BrowserSidebarListContext? { grid.context }

    /// Whether the window shows a card for the tile when the pointer rests on it.
    private var showsPreviews: Bool {
        sidebarInteraction?.tabPreview.isHosted == true && BrowserDeviceAppearanceStore.shared.previewsTabsOnHover
    }
    private var assignment: BrowserSpaceRuntimeAssignment { grid.assignment }

    var body: some View {
        let runtimeAssignment = self.runtimeAssignment
        let isSelected =
            context?.shows(tab.id) ?? grid.window?.showsTab(tab.id, in: assignment.spaceID)
            ?? (tab.id == grid.selectedTabID)
        let loaded = context?.isLoaded(tab.id) ?? true
        let isShared = context?.isSharedAsTab(tab.id) ?? false
        let multiSelection = context?.browser.tabMultiSelection
        let showsRejection = !reduceMotion && multiSelection?.rejectedPinnedIDs.contains(tab.id) == true
        let isPicking = context?.isPicking == true
        PinnedTabSelectionButton(
            tab: tab,
            favicons: grid.favicons,
            profileID: assignment.profileID,
            isSelected: isSelected,
            isLoaded: loaded,
            siteTheme: tab.iconMode.followsPage
                ? (grid.siteThemeAccent(runtimeAssignment) ?? tab.iconAccent)
                : tab.iconAccent,
            select: {
                guard isCurrentAndUnlocked else { return }
                // The touch-up that ends a lift also reaches this button;
                // opening the tile that was just dragged is not a select.
                if let reorder, reorder.state.suppressesActivation { return }
                grid.select(runtimeAssignment)
            },
            isMultiSelected: context.map { BrowserSidebarSelection.showsSelected(.tab(tab.id), in: $0) } ?? false,
            ownAccent: context?.space.settings.paint.primary,
            statusSource: statusSource,
            iconCustomization: iconCustomization
        )
        .browserPinnedTabPromotionDestination(
            id: BrowserTabPromotionID.value(for: tab.id),
            in: grid.promotionNamespace,
            anchor: BrowserPinnedTabPromotionAnchor(
                hasNamespace: grid.promotionNamespace != nil,
                isTransitionSource: isSelected,
                capabilities: grid.capabilities
            )
        )
        .accessibilityLabel(isLocked ? "" : tab.shownTitle)
        .accessibilityValue(
            isShared
                ? Text(
                    "\(BrowserChromeAccessibility.tabValue(isLoaded: loaded)), Shared",
                    comment: "Accessibility value of a pinned tab another page shares; the value is its loaded state.")
                : Text(BrowserChromeAccessibility.tabValue(isLoaded: loaded))
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .browserTabPreviewAccessibility(tab)
        // The tab's preview card names it where the window shows one.
        .help(isLocked || showsPreviews ? "" : tab.shownTitle)
        .browserTabPreviewSource(.tab(tab), in: context)
        .modifier(
            BrowserTabSelectionAccessibility(
                tabID: tab.id, spaceID: assignment.spaceID, browser: context?.browser,
                isActive: isSelected, isLoaded: loaded)
        )
        .modifier(
            BrowserTabSelectionTarget(
                tabID: tab.id, browser: context?.browser, assignment: assignment,
                isEnabled: context?.isCurrent(assignment) ?? false)
        )
        .phaseAnimator(
            [0.0, -4.0, 4.0, -3.0, 3.0, 0.0],
            trigger: multiSelection?.pinnedRejectionGeneration ?? 0
        ) { @Sendable content, offset in
            content.offset(x: showsRejection ? offset : 0)
        } animation: { @Sendable _ in
            .linear(duration: 0.055)
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                guard tab.placement == .pinned, tab.supportsSavedLocationEditing, isCurrentAndUnlocked,
                    context?.isPicking != true
                else { return }
                context?.restoreSavedLocation?(tab.id)
            }
        )
        .modifier(
            BrowserPlatformRowAuxiliaryClickModifier {
                guard context?.isLoaded(tab.id) == true, isCurrentAndUnlocked else { return }
                context?.unload(tab.id)
            }
        )
        .browserTabDraggable(
            tab: tab,
            favicons: grid.favicons,
            profileID: assignment.profileID,
            spaceID: assignment.spaceID,
            reorder: reorder,
            isTabSelected: isSelected
        )
        .modifier(
            BrowserTabContextMenu(
                tab: tab, context: context, capabilities: grid.capabilities,
                isEnabled: grid.capabilities.supportsOrganization && context != nil
            ) {
                if let context {
                    BrowserSidebarMenu(
                        subject: .tab(tab.id), context: context,
                        assignment: BrowserSpaceRuntimeAssignment(
                            spaceID: runtimeAssignment.spaceID, profileID: runtimeAssignment.profileID),
                        editing: BrowserSidebarMenuEditing(
                            rename: renameTab, changeIcon: beginChangingIcon,
                            editAddress: { [tabID = tab.id] in addressEdit = .init(tabID: tabID, address: $0) }))
                }
            }
        )
        .modifier(
            BrowserSavedAddressEditPopover(tabID: tab.id, request: $addressEdit, macArrowEdge: .leading) { address in
                context?.browser.setSavedAddress(
                    address, for: tab.id,
                    matching: BrowserSpaceRuntimeAssignment(
                        spaceID: runtimeAssignment.spaceID, profileID: runtimeAssignment.profileID))
            }
        )
        // The circle takes the status badge's corner while the sidebar picks.
        .modifier(BrowserTabStatusBadgeHost(tab: isPicking ? nil : statusSource, anchor: .tile))
        .overlay(alignment: .topTrailing) {
            if isPicking {
                BrowserTabPickMark(
                    isPicked: context?.picks(.tab(tab.id)) == true, size: BrowserTabPickMark.tileSize
                )
                .padding(CrestSpacing.extraExtraSmall)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
        }
        .animation(
            CrestMotion.contentState.unlessReducingMotion(reduceMotion),
            value: loaded
        )
        .crestCollectionItemTransition()
    }

    private var runtimeAssignment: BrowserTabRuntimeAssignment {
        BrowserTabRuntimeAssignment(tabID: tab.id, spaceID: assignment.spaceID, profileID: assignment.profileID)
    }

    private var isCurrentAndUnlocked: Bool {
        context?.isTabCurrent(runtimeAssignment) ?? false
    }

    /// The tab's page as its status badge reads it and acts on it.
    private var statusSource: BrowserTabStatusSource? {
        guard let context else { return nil }
        return BrowserTabStatusSource(tabID: tab.id, context: context, canAct: { isCurrentAndUnlocked })
    }

    private var iconActions: BrowserTabOrganizationAction? {
        guard let context else { return nil }
        return BrowserTabOrganizationAction(browser: context.browser, spaceAccess: context.spaceAccess)
    }

    private var isIconRequestLive: Bool {
        guard iconRequest == runtimeAssignment, grid.capabilities.supportsOrganization else { return false }
        return iconActions?.canCustomizePinnedIcon(for: runtimeAssignment) == true
    }

    private func beginChangingIcon() {
        guard grid.capabilities.supportsOrganization,
            iconActions?.canCustomizePinnedIcon(for: runtimeAssignment) == true
        else { return }
        iconRequest = runtimeAssignment
    }

    private var iconCustomization: BrowserIconCustomizationPresentation {
        let request = runtimeAssignment
        return BrowserIconCustomizationPresentation(
            isPresented: Binding(
                get: { isIconRequestLive },
                set: { isPresented in
                    if isPresented {
                        beginChangingIcon()
                    } else if iconRequest == request {
                        iconRequest = nil
                    }
                }
            ),
            title: "Tab Icon",
            currentEmoji: tab.emojiIcon,
            // Reset applies to explicit icon overrides.
            showsReset: !tab.iconMode.followsPage,
            resetTitle: "Use Website Icon",
            setEmoji: { emoji in
                guard isIconRequestLive else { return }
                iconActions?.setPinnedTabEmoji(emoji, for: request)
            },
            reset: {
                guard isIconRequestLive else { return }
                iconActions?.clearPinnedTabIcon(for: request)
            }
        )
    }
}
