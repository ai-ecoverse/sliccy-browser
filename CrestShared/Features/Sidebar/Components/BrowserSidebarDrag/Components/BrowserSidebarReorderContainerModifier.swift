import SwiftUI

/// Measures and moves a whole reorder item independently of its drag handle.
/// A folder registers this on its full section and arms the lift on its header.
struct BrowserSidebarReorderContainerModifier: ViewModifier {
    let item: BrowserSidebarReorderItem
    let section: BrowserSidebarReorderSection
    let reorder: BrowserSidebarReorderContext
    var parentItemID: BrowserSidebarReorderItemID?
    var isEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserSidebarScrollRegionID) private var scrollRegionID
    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @Environment(\.browserSidebarUsesVirtualRowGeometry) private var usesVirtualRowGeometry
    @Environment(\.browserTabCard) private var card
    @Environment(\.browserSidebarWindowDrop) private var windowDrop
    @Environment(\.browserInteractionCapabilities) private var capabilities

    /// Identity for this row's registration. A row that changes section keeps
    /// its item identity but is a different view on either side of the move, and
    /// the departing one leaves after the arriving one has measured itself —
    /// so removal has to name which view is leaving. See
    /// `BrowserSidebarReorderGeometry.RegisteredRow`.
    @State private var identity = UUID()

    private var state: BrowserSidebarReorderState { reorder.state }

    /// Whether the row tells where it lies. A list a finger scrolls follows
    /// its shown tab in every Space it keeps laid out, under a lock and while
    /// the tab's name is edited too, so there a row that takes no lift is
    /// measured all the same. A lift only aims among the rows of its Space.
    private var isMeasured: Bool { isEnabled || capabilities.supportsTouch }

    private var isLifted: Bool {
        isEnabled && state.isLifted(item.id)
    }

    private var displacement: CGSize {
        !isEnabled || state.picture.isLayoutActive || section.usesGridOrdering
            ? .zero : state.picture.displacement(for: item.id, in: item.spaceAssignment)
    }

    private var indicator: BrowserSidebarReorderIndicator? {
        !isEnabled || state.picture.isLayoutActive || section.usesGridOrdering
            ? nil : state.indicator(for: item.id, in: item.spaceAssignment)
    }

    private var topSpace: CGFloat {
        guard isEnabled, !usesVirtualRowGeometry, state.picture.isLayoutActive else { return 0 }
        return state.picture.rowGapSlot(for: item.id).topSpace
    }

    private var bottomSpace: CGFloat {
        guard isEnabled, !usesVirtualRowGeometry, state.picture.isLayoutActive else { return 0 }
        return state.picture.rowGapSlot(for: item.id).bottomSpace
    }
    private var hidesSource: Bool { isEnabled && state.hidesSource(item) }

    /// The height a lifted row's slot closes to. A list a finger scrolls makes
    /// its rows lazily, and a lazy stack whose first visible place is a row of
    /// no height loses a row as that one moves away, so there the slot keeps a
    /// point. Less than half of one still loses rows. The Mac's native list
    /// makes its own rows.
    private var closedSlotHeight: CGFloat { capabilities.supportsTouch ? 1 : 0 }

    @ViewBuilder
    func body(content: Content) -> some View {
        if usesVirtualRowGeometry, card != nil {
            // A list of cards measures them all at once, and each steps aside
            // where it is drawn. The carried one keeps its place in the list,
            // unseen, while the others close over it.
            let landingRevealID = isEnabled ? state.landing.revealID(for: item) : nil
            content
                .opacity(hidesSource ? 0 : 1)
                .animation(nil, value: hidesSource)
                .modifier(BrowserSidebarLandingReadinessObserver(landingRevealID: landingRevealID, state: state))
                .modifier(BrowserSidebarReorderCardStep(itemID: item.id, state: state))
        } else if usesVirtualRowGeometry {
            // Virtual tab runs manage drag displacement, gaps, and collapsed
            // lift height at the run level; reading none of them from
            // `state.picture` here keeps every mounted tab row from redrawing
            // each time the lift's target moves.
            let landingRevealID = isEnabled ? state.landing.revealID(for: item) : nil
            content
                .frame(minHeight: state.landing.height(for: item), alignment: .top)
                .opacity(hidesSource ? 0 : 1)
                .animation(nil, value: hidesSource)
                .modifier(BrowserSidebarLandingReadinessObserver(landingRevealID: landingRevealID, state: state))
        } else {
            let topGap = topSpace
            let bottomGap = bottomSpace
            let landingRevealID = isEnabled ? state.landing.revealID(for: item) : nil
            let measured =
                content
                // Keep the gesture's content alive at its lifted dimensions while
                // its layout slot closes. Removing the view would cancel the drag.
                .frame(
                    height: isLifted && state.picture.isLayoutActive && !section.usesGridOrdering
                        ? state.geometry.frame(ofRow: item.id, in: item.spaceAssignment)?.height : nil,
                    alignment: .top
                )
                .frame(minHeight: state.landing.height(for: item), alignment: .top)
                .modifier(
                    BrowserSidebarReorderRowGeometryObserver(
                        item: item,
                        section: section,
                        state: state,
                        parentItemID: parentItemID,
                        isMeasured: isMeasured,
                        isLifted: isLifted,
                        identity: identity,
                        scrollRegionID: scrollRegionID,
                        scrollContentSpace: scrollContentSpace,
                        windowDrop: windowDrop,
                        usesVirtualRowGeometry: usesVirtualRowGeometry
                    )
                )
            measured
                .offset(x: displacement.width, y: displacement.height)
                .opacity(hidesSource ? 0 : 1)
                .animation(nil, value: hidesSource)
                .frame(
                    height: isLifted && state.picture.isLayoutActive && !section.usesGridOrdering
                        ? closedSlotHeight : nil,
                    alignment: .top
                )
                .modifier(BrowserSidebarLandingReadinessObserver(landingRevealID: landingRevealID, state: state))
                .overlay(alignment: indicatorAlignment) {
                    if let indicator {
                        BrowserSidebarReorderIndicatorLine(indicator: indicator)
                    }
                }
                .padding(.top, topGap)
                .padding(.bottom, bottomGap)
                .overlay(alignment: .top) {
                    if topGap > 0 {
                        BrowserSidebarReorderGap(height: topGap)
                    }
                }
                .overlay(alignment: .bottom) {
                    if bottomGap > 0 {
                        BrowserSidebarReorderGap(height: bottomGap)
                    }
                }
                // Layout capacity moves with the gap, across section boundaries.
                .animation(
                    CrestMotion.dragSource.unlessReducingMotion(reduceMotion),
                    value: ReorderGapAnimationState(
                        topSpace: topGap,
                        bottomSpace: bottomGap,
                        liftedHeight: isLifted ? state.picture.activeLiftHeight : 0
                    )
                )
                .animation(
                    CrestMotion.dragSource.unlessReducingMotion(reduceMotion),
                    value: displacement
                )
        }
    }

    private struct ReorderGapAnimationState: Equatable {
        let topSpace: CGFloat
        let bottomSpace: CGFloat
        let liftedHeight: CGFloat
    }

    private var indicatorAlignment: Alignment {
        guard let indicator else { return .top }
        switch (indicator.flowsHorizontally, indicator.side) {
        case (true, .before): return .leading
        case (true, .after): return .trailing
        case (false, .before): return .top
        case (false, .after): return .bottom
        }
    }

}

extension View {
    func browserSidebarReorderContainer(
        item: BrowserSidebarReorderItem,
        section: BrowserSidebarReorderSection,
        reorder: BrowserSidebarReorderContext,
        parentItemID: BrowserSidebarReorderItemID? = nil,
        isEnabled: Bool = true
    ) -> some View {
        modifier(
            BrowserSidebarReorderContainerModifier(
                item: item, section: section, reorder: reorder, parentItemID: parentItemID, isEnabled: isEnabled))
    }
}

private struct BrowserSidebarReorderRowGeometryObserver: ViewModifier {
    let item: BrowserSidebarReorderItem
    let section: BrowserSidebarReorderSection
    let state: BrowserSidebarReorderState
    let parentItemID: BrowserSidebarReorderItemID?
    let isMeasured: Bool
    let isLifted: Bool
    let identity: UUID
    let scrollRegionID: UUID?
    let scrollContentSpace: NamedCoordinateSpace?
    let windowDrop: BrowserSidebarWindowDrop?
    let usesVirtualRowGeometry: Bool

    @Environment(\.browserSidebarSelectionStage) private var selectionStage
    @Environment(\.browserTabCard) private var card

    /// A card that measures itself stands in a pile: the other lists of cards
    /// measure theirs all at once. A row stands as its section does.
    private var arrangement: CarryArrangement? { card == nil ? nil : .pile }

    /// What the row last measured. A row that leaves the screen and comes back
    /// in the same place measures nothing new, so it registers this again.
    @State private var measuredRow: BrowserSidebarReorderRow?
    /// Whether the row left the screen. A row a list animates out can be
    /// measured once more after it left, and a drop would then aim at a place
    /// that is no longer in the list.
    @State private var departure = Departure()

    @ViewBuilder
    func body(content: Content) -> some View {
        if usesVirtualRowGeometry {
            content
        } else {
            content
                .onGeometryChange(for: BrowserSidebarReorderRow?.self) { proxy in
                    // Availability participates in the measured value so an
                    // unchanged frame is registered again when its Space returns.
                    guard isMeasured else { return nil }
                    let frame =
                        if let scrollContentSpace {
                            proxy.frame(in: scrollContentSpace)
                        } else {
                            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                        }
                    return BrowserSidebarReorderRow(
                        id: item.id, space: item.spaceAssignment, section: section,
                        frame: frame, parentItemID: parentItemID, arrangement: arrangement)
                } action: { row in
                    measuredRow = row
                    guard let row else {
                        removeRow(item.id)
                        return
                    }
                    register(row)
                }
                .onAppear {
                    departure.hasLeft = false
                    if let measuredRow, measuredRow.id == item.id { register(measuredRow) }
                }
                .onChange(of: item.id) { oldID, _ in
                    removeRow(oldID)
                }
                .onDisappear {
                    departure.hasLeft = true
                    removeRow(item.id)
                }
        }
    }

    private func register(_ row: BrowserSidebarReorderRow) {
        // While lifted, this row's reported frame follows the pointer.
        // Registering it would re-sort the section under the drag and
        // corrupt the slot indices, so keep the frame it lifted from.
        guard !isLifted, !departure.hasLeft else { return }
        let globalRow = state.geometry.register(
            row: row,
            owner: identity,
            scrollRegionID: scrollRegionID,
            isContentRelative: scrollContentSpace != nil
        )
        windowDrop?.didMeasureRow(globalRow)
        selectionStage?.rowDidMove?(item.id)
    }

    private func removeRow(_ id: BrowserSidebarReorderItemID) {
        state.geometry.removeRow(id, owner: identity)
        selectionStage?.rowDidMove?(id)
    }

    /// Kept in an object, so a measurement in the same update as the
    /// disappearance reads it as it is now.
    private final class Departure {
        var hasLeft = false
    }
}

/// Moves a card out of the way of a lift, as far as the core lays its list out
/// anew. It reads the lift itself, so only what moves the card redraws.
private struct BrowserSidebarReorderCardStep: ViewModifier {
    let itemID: BrowserSidebarReorderItemID
    let state: BrowserSidebarReorderState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        let step = state.picture.step(of: itemID)
        // The core counts from the left, and an offset from where the list
        // starts to read.
        let offset = CGSize(
            width: layoutDirection.semanticHorizontalTranslation(step?.x ?? 0), height: step?.y ?? 0)
        content
            .offset(offset)
            .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: offset)
    }
}

extension EnvironmentValues {
    /// True inside a recycled fixed-stride tab run whose container registers
    /// row frames and hit targets once for the run instead of per row.
    @Entry var browserSidebarUsesVirtualRowGeometry = false
}

/// Measures a row only while a drop landing is waiting to reveal it, keeping
/// idle and scrolling rows free of an extra `onGeometryChange` observer while
/// preserving `content`'s structural view identity across reveal and handoff.
struct BrowserSidebarLandingReadinessObserver: ViewModifier {
    let landingRevealID: UUID?
    let state: BrowserSidebarReorderState

    func body(content: Content) -> some View {
        content
            .background {
                if let landingRevealID {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .onGeometryChange(for: UUID?.self) { proxy in
                            proxy.size.height > 0 ? landingRevealID : nil
                        } action: { id in
                            if let id { state.landing.rowIsReady(id) }
                        }
                }
            }
    }
}
