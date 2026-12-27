import SwiftUI

/// Registers a sidebar drop zone, clipped to its visible scroll and pager regions.
struct BrowserSidebarReorderZoneModifier: ViewModifier {
    let target: BrowserSidebarReorderZone.Target
    let state: BrowserSidebarReorderState
    /// An inactive zone unregisters itself, so a folder can offer "drop inside"
    /// only while it is collapsed without changing the view's identity.
    var isActive = true
    /// Row-local targets follow the input role without invalidating row content.
    var requiresSelectedSpace = false
    /// Trimmed from the top of the zone. A folder group's nested-folder section
    /// must not claim the group's own header row, or the header stops being a
    /// place to drop *beside* the folder.
    var topInset: CGFloat = 0
    var minimumHeight: CGFloat = 0
    /// The visible part of a scrolling lane the zone sits in, in global
    /// coordinates. What the lane scrolled out of view takes no drop, so a
    /// Space chip hidden past the picker's edge cannot claim a lift released
    /// over the page beside it.
    var visibleRegion: CGRect? = nil
    /// Whether the zone opens as a lift begins, and takes its room then.
    var opensForLift = false
    /// How the zone lays its rows out, or nil for as its section stands.
    var arrangement: CarryArrangement? = nil

    /// Identity for this registration. The mobile space pager keeps neighbouring
    /// pages alive and they register the same targets, so registrations must not
    /// key on the target or offscreen pages clobber the visible one.
    @State private var identity = UUID()
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.browserSidebarScrollRegionID) private var scrollRegionID
    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @Environment(\.browserSidebarDropViewportID) private var sidebarViewportID
    @Environment(\.sidebarSpaceIsSelected) private var isSelected
    @Environment(\.sidebarSpacePresentation) private var presentation
    @Environment(\.browserPinnedTabArrangement) private var pinnedArrangement

    func body(content: Content) -> some View {
        let isActive =
            self.isActive
            && (!requiresSelectedSpace
                || SidebarSpaceRole.permitsInteraction(isSelected: isSelected, isAvailable: true))
        let contentSpace = visibleRegion == nil ? scrollContentSpace : nil
        // Zones inside a scrolling list are only queried during an active
        // drag lift. Mounting the geometry observer in a conditional background
        // keeps `content`'s structural identity intact while eliminating dozens
        // of per-scroll-frame AttributeGraph geometry passes when idle. A touch
        // lift is held before it moves, which leaves time to measure. A
        // pointer's begins with the move that may already end it, so its zones
        // are measured beforehand, as the rows beside them are.
        let observesZone =
            contentSpace == nil
            || (isActive && isSelected != false && (state.hasLiftInFlight || !capabilities.supportsTouch))
        content
            .background {
                if observesZone {
                    BrowserSidebarReorderZoneGeometryObserver(
                        target: target,
                        state: state,
                        isActive: isActive,
                        topInset: topInset,
                        minimumHeight: minimumHeight,
                        visibleRegion: visibleRegion,
                        opensForLift: opensForLift,
                        arrangement: arrangement,
                        identity: identity,
                        supportsTouch: capabilities.supportsTouch,
                        scrollRegionID: scrollRegionID,
                        contentSpace: contentSpace,
                        sidebarViewportID: sidebarViewportID,
                        space: presentation?.assignment,
                        pinnedArrangement: pinnedArrangement
                    )
                }
            }
    }
}

private struct BrowserSidebarReorderZoneGeometryObserver: View {
    let target: BrowserSidebarReorderZone.Target
    let state: BrowserSidebarReorderState
    let isActive: Bool
    let topInset: CGFloat
    let minimumHeight: CGFloat
    let visibleRegion: CGRect?
    let opensForLift: Bool
    let arrangement: CarryArrangement?
    let identity: UUID
    let supportsTouch: Bool
    let scrollRegionID: UUID?
    let contentSpace: NamedCoordinateSpace?
    let sidebarViewportID: UUID?
    let space: BrowserSpaceRuntimeAssignment?
    let pinnedArrangement: BrowserPinnedTabArrangement

    /// What the zone last measured. A zone that leaves the screen and comes
    /// back in the same place measures nothing new, so it registers this again.
    @State private var measuredZone: BrowserSidebarReorderZone?

    var body: some View {
        let isActive = isActive
        let target = target
        let topInset = topInset
        let minimumHeight = minimumHeight
        let visibleRegion = visibleRegion
        let opensForLift = opensForLift
        let arrangement = arrangement
        let supportsTouch = supportsTouch
        let space = space
        let pinnedArrangement = pinnedArrangement
        let contentSpace = contentSpace
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onGeometryChange(for: BrowserSidebarReorderZone?.self) { proxy in
                guard isActive else { return nil }
                let measuredFrame =
                    if let contentSpace {
                        proxy.frame(in: contentSpace)
                    } else {
                        proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                    }
                var frame = Self.resolvedFrame(measuredFrame, topInset: topInset)
                if let visibleRegion {
                    frame = frame.intersection(visibleRegion)
                    guard !frame.isNull, !frame.isEmpty else { return nil }
                }
                return BrowserSidebarReorderZone(
                    target: target,
                    frame: frame,
                    minimumHeight: minimumHeight,
                    supportsTouch: supportsTouch,
                    pinnedArrangement: pinnedArrangement,
                    opensForLift: opensForLift,
                    space: space,
                    arrangement: arrangement)
            } action: { zone in
                measuredZone = zone
                guard let zone else {
                    state.geometry.removeZone(for: identity)
                    return
                }
                register(zone)
            }
            .onAppear {
                if let measuredZone { register(measuredZone) }
            }
            .onDisappear {
                state.geometry.removeZone(for: identity)
            }
    }

    private func register(_ zone: BrowserSidebarReorderZone) {
        state.geometry.register(
            zone: zone,
            for: identity,
            sidebarViewportID: sidebarViewportID,
            scrollRegionID: scrollRegionID,
            isContentRelative: contentSpace != nil
        )
    }

    /// The zone below `topInset`, which a zone leaves to what stands above
    /// it.
    nonisolated private static func resolvedFrame(_ frame: CGRect, topInset: CGFloat) -> CGRect {
        guard topInset > 0, frame.height > topInset else { return frame }
        return CGRect(
            x: frame.minX,
            y: frame.minY + topInset,
            width: frame.width,
            height: frame.height - topInset
        )
    }
}

extension View {
    func browserSidebarReorderZone(
        _ target: BrowserSidebarReorderZone.Target,
        state: BrowserSidebarReorderState,
        isActive: Bool = true,
        requiresSelectedSpace: Bool = false,
        topInset: CGFloat = 0,
        minimumHeight: CGFloat = 0,
        visibleRegion: CGRect? = nil,
        opensForLift: Bool = false,
        arrangement: CarryArrangement? = nil
    ) -> some View {
        modifier(
            BrowserSidebarReorderZoneModifier(
                target: target,
                state: state,
                isActive: isActive,
                requiresSelectedSpace: requiresSelectedSpace,
                topInset: topInset, minimumHeight: minimumHeight, visibleRegion: visibleRegion,
                opensForLift: opensForLift, arrangement: arrangement
            )
        )
    }
}
