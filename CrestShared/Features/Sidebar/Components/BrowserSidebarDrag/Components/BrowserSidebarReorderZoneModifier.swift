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
                        identity: identity,
                        supportsTouch: capabilities.supportsTouch,
                        scrollRegionID: scrollRegionID,
                        contentSpace: contentSpace,
                        sidebarViewportID: sidebarViewportID,
                        space: presentation?.assignment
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
    let identity: UUID
    let supportsTouch: Bool
    let scrollRegionID: UUID?
    let contentSpace: NamedCoordinateSpace?
    let sidebarViewportID: UUID?
    let space: BrowserSpaceRuntimeAssignment?

    /// What the zone last measured. A zone that leaves the screen and comes
    /// back in the same place measures nothing new, so it registers this again.
    @State private var measuredZone: BrowserSidebarReorderZone?

    var body: some View {
        let isActive = isActive
        let target = target
        let topInset = topInset
        let minimumHeight = minimumHeight
        let visibleRegion = visibleRegion
        let supportsTouch = supportsTouch
        let space = space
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
                var frame = Self.resolvedFrame(measuredFrame, target: target, topInset: topInset)
                if let visibleRegion {
                    frame = frame.intersection(visibleRegion)
                    guard !frame.isNull, !frame.isEmpty else { return nil }
                }
                return BrowserSidebarReorderZone(
                    target: target,
                    frame: frame,
                    minimumHeight: minimumHeight,
                    supportsTouch: supportsTouch,
                    space: space)
            } action: { zone in
                measuredZone = zone
                guard let zone else {
                    state.removeZone(for: identity)
                    return
                }
                register(zone)
            }
            .onAppear {
                if let measuredZone { register(measuredZone) }
            }
            .onDisappear {
                state.removeZone(for: identity)
            }
    }

    private func register(_ zone: BrowserSidebarReorderZone) {
        state.register(
            zone: zone,
            for: identity,
            sidebarViewportID: sidebarViewportID,
            scrollRegionID: scrollRegionID,
            isContentRelative: contentSpace != nil
        )
    }

    /// A nesting target claims only the middle of its row so the edges stay
    /// available for reordering past it.
    nonisolated private static func resolvedFrame(
        _ frame: CGRect, target: BrowserSidebarReorderZone.Target, topInset: CGFloat
    ) -> CGRect {
        if target.nests { return BrowserSidebarReorderZone.nestingFrame(for: frame) }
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
        visibleRegion: CGRect? = nil
    ) -> some View {
        modifier(
            BrowserSidebarReorderZoneModifier(
                target: target,
                state: state,
                isActive: isActive,
                requiresSelectedSpace: requiresSelectedSpace,
                topInset: topInset, minimumHeight: minimumHeight, visibleRegion: visibleRegion
            )
        )
    }
}
