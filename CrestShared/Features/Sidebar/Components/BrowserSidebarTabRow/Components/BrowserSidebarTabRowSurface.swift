import SwiftUI
import UniformTypeIdentifiers

/// Everything wrapped around a tab row's content: its band, its selection and
/// hover treatment, and every gesture the row answers.
///
/// Two things about this chain are load-bearing and invisible in the code.
///
/// **The lift is armed before the menu.** `browserTabDraggable` must stay above
/// `contextMenu`. On a touch shell the lift *is* drag-and-drop —
/// `UIContextMenuInteraction` cancels any gesture that competes with it, so
/// drag-and-drop is the only path the system arbitrates against a menu — and the
/// row is the view that carries both. Move the menu under the drag source and
/// holding a row raises the menu with nothing left to pull.
///
/// **A row claims at most one promotion anchor.** The pairing below is an
/// either/or: `browserTabPromotionDestination` for a shell that grows a surface
/// out of the row through matched geometry, `BrowserPlatformTabPromotionSource`
/// for one that pushes a page with the system's navigation zoom. Both anchor the
/// same identity, and both are presentation transforms over the exact view the
/// drag interaction lifts. Two of them, or one with no partner to pair with, and
/// the lift stops starting — which is what
/// `BrowserInteractionCapabilities.usesMatchedGeometryPromotionDestination` and
/// `BrowserInteractionCapabilities.pairsRowWithPromotedSurface` exist to keep
/// from happening.
struct BrowserSidebarTabRowSurface: ViewModifier {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let configuration: BrowserSidebarTabRowConfiguration
    let interaction: BrowserSidebarTabRowInteractionContext
    var statusMarks: [BrowserTabStatusMark]? = nil

    @Environment(\.browserSidebarRowJoinsReorder) private var joinsReorder

    func body(content: Content) -> some View {
        content
            .modifier(
                BrowserSidebarTabRowBand(
                    configuration: configuration, isHovering: interaction.isHovering, statusMarks: statusMarks)
            )
            .browserTabPromotionDestination(
                id: usesMatchedGeometryPromotion ? configuration.promotionID : "",
                in: usesMatchedGeometryPromotion ? configuration.promotionNamespace : nil,
                isActive: usesMatchedGeometryPromotion
            )
            .modifier(
                BrowserPlatformTabPromotionSourceModifier(
                    id: configuration.isPromotionSource ? configuration.promotionID : "",
                    namespace: configuration.isPromotionSource ? configuration.promotionNamespace : nil,
                    usesNativeNavigationTransition:
                        configuration.capabilities.usesNativeNavigationTransition,
                    isEnabled: configuration.isPromotionSource
                )
            )
            .padding(.horizontal, configuration.surfaceHorizontalInset)
            .modifier(
                BrowserSidebarTabRowContainerHitTargets(
                    tabID: configuration.tab.id,
                    browser: configuration.browser,
                    assignment: configuration.assignment,
                    state: sidebarInteraction.sidebarReorderState,
                    joinsReorder: joinsReorder,
                    isSelectionEnabled: configuration.isAvailableForDisplay && !interaction.isRenaming,
                    dismissFromAuxiliaryClick: interaction.dismissFromAuxiliaryClick
                )
            )
            .contentShape(.rect)
            .modifier(BrowserPlatformRowHoverModifier(isHovering: interaction.isHovering))
            .browserTabDraggable(
                tab: configuration.tab,
                favicons: configuration.favicons,
                profileID: configuration.profileID,
                spaceID: configuration.spaceID,
                dragState: sidebarInteraction.tabDragState,
                reorder: joinsReorder
                    ? BrowserSidebarReorderContext(
                        browser: configuration.browser,
                        spaceAccess: configuration.spaceAccess,
                        state: sidebarInteraction.sidebarReorderState
                    ) : nil,
                parentSplitGroupID: configuration.isSplitGroupMember ? configuration.tab.splitGroupID : nil,
                isEnabled: !interaction.isRenaming
                    && configuration.isAvailableForDisplay
                    && configuration.capabilities.supportsOrganization,
                requiresSelectedSpace: true,
                isTabSelected: configuration.isSelected
            )
            .modifier(
                BrowserSidebarCurrentTabNestTarget(
                    tabID: configuration.tab.id,
                    state: sidebarInteraction.sidebarReorderState,
                    isEnabled: configuration.tab.splitGroupID == nil
                        && !configuration.tab.placement.isDurable
                        && configuration.tab.folderID == nil
                        && configuration.isAvailableForDisplay && joinsReorder
                )
            )
            .crestCollectionItemTransition()
            .accessibilityElement(children: .contain)
            .modifier(
                BrowserTabContextMenu(
                    tab: configuration.tab, context: configuration.context,
                    capabilities: configuration.capabilities,
                    isEnabled: configuration.capabilities.supportsOrganization
                ) { organizationMenu }
            )
    }

    /// Opening the menu ends any drag the same row had started. The lift and
    /// the long press are the same gesture up to the moment one of them wins,
    /// and a menu that opens over a live drag leaves the list mid-reorder.
    private var organizationMenu: some View {
        BrowserTabOrganizationMenu(
            tab: configuration.tab,
            context: configuration.context,
            assignment: configuration.runtimeAssignment,
            isLoaded: configuration.isLoaded,
            renameTab: interaction.beginRenaming,
            changeIcon: interaction.beginChangingIcon
        )
        .tint(.primary)
        .onAppear {
            sidebarInteraction.tabDragState.contextMenuDidOpen(
                for: configuration.runtimeAssignment
            )
            // Both states, because the two lifts are different machines: the
            // pointer drag reports through `tabDragState`, and the touch lift
            // through the reorder state, which has no session left to hear
            // from once this menu has the press.
            sidebarInteraction.sidebarReorderState
                .yieldToCompetingInteraction()
        }
        .onDisappear {
            sidebarInteraction.tabDragState.contextMenuDidClose(
                for: configuration.runtimeAssignment
            )
        }
    }

    private var usesMatchedGeometryPromotion: Bool {
        configuration.isSelected
            && configuration.capabilities.usesMatchedGeometryPromotionDestination
    }
}

/// The band a tab row draws: its content at the row's height, on the row's
/// surface, with the room the row keeps from its neighbours. A picture of a
/// row draws it too, without anything the row answers.
struct BrowserSidebarTabRowBand: ViewModifier {
    let configuration: BrowserSidebarTabRowConfiguration
    @Binding var isHovering: Bool
    var statusMarks: [BrowserTabStatusMark]? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var minHeight: CGFloat {
        configuration.capabilities.tabRowHeight(
            tabScale: BrowserDeviceAppearanceStore.shared.tabScale, dynamicTypeSize: dynamicTypeSize)
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity)
            .frame(
                minHeight: minHeight,
                maxHeight: configuration.metrics.fillsRowHeight ? minHeight : nil
            )
            .contentShape(.rect)
            .modifier(
                BrowserSidebarTabRowAppearance(
                    configuration: configuration, isHovering: $isHovering, statusMarks: statusMarks)
            )
            .padding(
                .vertical,
                BrowserSidebarDensity.current.rowSeparation(
                    hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders == .all) / 2
            )
    }
}

/// Hover updates the row's appearance without rebuilding its input modifiers.
private struct BrowserSidebarTabRowAppearance: ViewModifier {
    let configuration: BrowserSidebarTabRowConfiguration
    @Binding var isHovering: Bool
    var statusMarks: [BrowserTabStatusMark]? = nil
    @Environment(\.sidebarLayerDepth) private var depth
    @Environment(\.browserSidebarRowLook) private var fixedLook
    @Environment(\.browserSidebarSelectionStage) private var selectionStage
    @Environment(\.browserSidebarSelectionGlide) private var selectionGlide

    /// What the row draws of the selection: what its list says, or the
    /// selection on its way from it or to it, or all of it where the row's
    /// tab is selected and neither says.
    private var look: BrowserSidebarRowLook {
        if let fixedLook { return fixedLook }
        if let selectionStage { return selectionStage.look(of: configuration.tab.id) }
        if let look = selectionGlide?.look(of: configuration.tab.id) { return look }
        return configuration.isSelected ? .selected : .resting
    }

    func body(content: Content) -> some View {
        let look = self.look
        // A selected tab whose list moves the selection lets the selection
        // alone show the press.
        let isLed = configuration.isSelected && (fixedLook != nil || selectionStage != nil)
        content
            .background {
                if statusMarks?.isEmpty != true {
                    BrowserTabStatusSurfaces(
                        tab: BrowserTabStatusSource(
                            tabID: configuration.tab.id, context: configuration.context,
                            canAct: { configuration.isCurrentAndUnlocked }),
                        style: BrowserTabStatusSurfaceStyle(
                            accent: accent, cornerRadius: BrowserSidebarMetrics.layerCornerRadius(depth: depth),
                            barOpacity: CrestOpacity.statusSurface),
                        precomputedMarks: statusMarks
                    )
                }
            }
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: BrowserDeviceAppearanceStore.shared.tabs,
                    accent: accent,
                    isPinned: false,
                    isSelected: look.readsSelected,
                    isHovering: !isLed
                        && (isHovering
                            || (!configuration.isSplitGroupMember
                                && BrowserSidebarSelection.showsSelected(
                                    .tab(configuration.tab.id), in: configuration.context))),
                    drawsSelection: look.drawsSurface
                )
            )
            .modifier(BrowserSelectedTabRowAppearance(isSelected: look.readsSelected))
    }

    private var accent: Color {
        (BrowserDeviceAppearanceStore.shared.tabs.color ?? branding?.primaryColor ?? SpaceBranding.fallbackColor).color
    }

    private var branding: SpaceBranding? {
        configuration.spacePresentation?.branding
            ?? configuration.context.space.settings.look
    }
}

/// A selected row reads as its selected tab style draws it: ink on Crest's
/// white paper on every Space, or on the device's material, the label color
/// in the scheme its material color gives it. Any other row keeps the
/// Space's ink. The Library's chips read the same way.
///
/// Both states set the same modifiers, so selecting a row changes values
/// rather than the row's structure.
struct BrowserSelectedTabRowAppearance: ViewModifier {
    let isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.deviceColorScheme) private var deviceColorScheme
    @Environment(\.spaceChromeForeground) private var spaceForeground

    func body(content: Content) -> some View {
        // Only the selected row reads the style, so changing it leaves the rest be.
        let style = isSelected ? BrowserDeviceAppearanceStore.shared.tabs.selectedTabStyle : .standard
        let materialScheme = CrestSurfaceTone.shownScheme(over: colorScheme, window: deviceColorScheme)
        content
            .foregroundStyle(isSelected ? AnyShapeStyle(style.foreground) : AnyShapeStyle(.primary))
            .environment(\.spaceChromeForeground, isSelected ? nil : spaceForeground)
            .environment(\.colorScheme, isSelected ? style.contentScheme(onMaterial: materialScheme) : colorScheme)
    }
}

extension EnvironmentValues {
    /// Whether a tab row takes its place in the sidebar's reorder layout,
    /// measured as the tab's row and dragged as it. A row drawn outside the
    /// sidebar, as a folder's card draws its tabs, joins it only while the
    /// sidebar shows no row of the same tab, which would otherwise share it.
    @Entry var browserSidebarRowJoinsReorder = true
}

/// Leaves a row's place empty while the list's selection carries it. Its badge
/// goes with it, so this lies over everything the row draws.
struct BrowserSidebarCarriedRow: ViewModifier {
    let tabID: UUID

    @Environment(\.browserSidebarSelectionStage) private var selectionStage

    func body(content: Content) -> some View {
        content.opacity(selectionStage?.look(of: tabID).opacity ?? 1)
    }
}

private struct BrowserSidebarCurrentTabNestTarget: ViewModifier {
    let tabID: UUID
    let state: BrowserSidebarReorderState
    let isEnabled: Bool

    func body(content: Content) -> some View {
        // Keep the overlay structurally stable around `content` and check the
        // scoped `createFolderTargetTabID` inside it so picking up or dropping
        // a tab never destroys and recreates every open tab row subtree.
        content
            .overlay {
                if isEnabled, state.createFolderTargetTabID == tabID {
                    BrowserFolderNestDropHighlight(
                        state: state, target: .currentTab(tabID))
                }
            }
    }
}

/// Reuses the tab row's already-measured reorder frame for multi-selection and
/// middle-click hit testing inside a scrolling sidebar list, avoiding duplicate
/// geometry observers and per-row AppKit gesture bridges during scrolling.
/// Rows drawn outside the scrolling sidebar list (such as a folder preview
/// card) attach their own selection and auxiliary-click modifiers directly.
private struct BrowserSidebarTabRowContainerHitTargets: ViewModifier {
    let tabID: UUID
    let browser: BrowserStore
    let assignment: BrowserSpaceRuntimeAssignment
    let state: BrowserSidebarReorderState
    let joinsReorder: Bool
    let isSelectionEnabled: Bool
    let dismissFromAuxiliaryClick: @MainActor () -> Void

    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @State private var owner = UUID()
    @State private var disabledTabID: UUID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if joinsReorder, scrollContentSpace != nil {
            content
                .onChange(of: isSelectionEnabled, initial: true) { _, enabled in
                    updateDisabledSelection(tabID: tabID, assignment: assignment, enabled: enabled)
                }
                .onChange(of: tabID) { oldTabID, newTabID in
                    if disabledTabID == oldTabID || !isSelectionEnabled {
                        clearDisabledSelection(for: oldTabID, in: assignment)
                        updateDisabledSelection(tabID: newTabID, assignment: assignment, enabled: isSelectionEnabled)
                    }
                }
                .onChange(of: assignment) { oldAssignment, newAssignment in
                    if let disabledTabID {
                        state.setRowSelectionDisabled(false, for: .tab(disabledTabID), in: oldAssignment, owner: owner)
                        self.disabledTabID = nil
                    }
                    updateDisabledSelection(tabID: tabID, assignment: newAssignment, enabled: isSelectionEnabled)
                }
                .onDisappear {
                    clearDisabledSelection(for: disabledTabID ?? tabID, in: assignment)
                }
        } else {
            content
                .modifier(
                    BrowserTabSelectionTarget(
                        tabID: tabID, browser: browser,
                        assignment: assignment,
                        isEnabled: isSelectionEnabled)
                )
                .modifier(
                    BrowserPlatformRowAuxiliaryClickModifier(
                        perform: dismissFromAuxiliaryClick
                    )
                )
        }
    }

    private func updateDisabledSelection(
        tabID: UUID, assignment: BrowserSpaceRuntimeAssignment, enabled: Bool
    ) {
        if enabled {
            clearDisabledSelection(for: tabID, in: assignment)
        } else {
            if let existing = disabledTabID, existing != tabID {
                state.setRowSelectionDisabled(false, for: .tab(existing), in: assignment, owner: owner)
            }
            disabledTabID = tabID
            state.setRowSelectionDisabled(true, for: .tab(tabID), in: assignment, owner: owner)
        }
    }

    private func clearDisabledSelection(for tabID: UUID, in assignment: BrowserSpaceRuntimeAssignment) {
        guard disabledTabID != nil else { return }
        disabledTabID = nil
        state.setRowSelectionDisabled(false, for: .tab(tabID), in: assignment, owner: owner)
    }
}
