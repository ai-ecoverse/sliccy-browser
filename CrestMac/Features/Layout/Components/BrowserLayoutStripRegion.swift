import SwiftUI

/// Makes a strip's scrolling line of open tabs a holder of the window's
/// shared carry: it names the strip to the chips it draws, which register
/// through it, and tells the carry where it shows them, how far they scroll
/// while a lift holds them still, and the window's edge the strip stands
/// along, from which the parts of its chips float inward.
struct BrowserLayoutStripRegion: ViewModifier {
    // MARK: - Variables

    /// How the strip lays its chips out: across a bar or down a rail.
    let arrangement: CarryArrangement
    /// The room between two chips along the strip.
    let spacing: CGFloat
    /// How long a chip carried in from elsewhere stands along the strip.
    let arrivingLength: CGFloat
    let space: SpaceModel
    let reorder: BrowserSidebarReorderContext
    /// Whether the strip takes part in the carry: the shown Space's page,
    /// outside the editor.
    let isActive: Bool

    /// The strip, as the core names the holder of its rows, and the scroll
    /// viewport they show through.
    @State private var id = UUID()
    /// The edge of the window the bar or side holding the strip stands
    /// along.
    @Environment(\.browserLayoutEdge) private var edge
    @Environment(\.layoutDirection) private var layoutDirection

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let geometry = reorder.state.geometry
        let isActive = isActive
        content
            .environment(
                \.browserLayoutStripHolder,
                BrowserLayoutStripHolder(
                    id: id, arrangement: arrangement, spacing: spacing, arrivingLength: arrivingLength, space: space,
                    reorder: reorder, isActive: isActive, edge: edge)
            )
            .onChange(of: isActive ? edge : nil, initial: true) { _, edge in
                guard let edge else {
                    geometry.removeHolder(id)
                    return
                }
                geometry.register(holder: id, edge: edge)
            }
            .onGeometryChange(for: CGRect?.self) { proxy in
                isActive ? proxy.frame(in: BrowserSidebarReorderSpace.globalSpace) : nil
            } action: { frame in
                guard let frame else {
                    geometry.removeScrollRegion(for: id)
                    return
                }
                geometry.register(scrollRegionFrame: frame, for: id)
            }
            // The chips scroll under a lift that holds them still. The scroll
            // counts from the strip's leading end, and where the chips stand
            // from the left.
            .onScrollGeometryChange(for: CGPoint.self) {
                $0.visibleRect.origin
            } action: { old, new in
                let ahead = layoutDirection == .rightToLeft ? new.x - old.x : old.x - new.x
                geometry.scrollableContentDidMove(in: id, by: CGSize(width: ahead, height: old.y - new.y))
            }
            .onDisappear {
                geometry.removeScrollRegion(for: id)
                geometry.removeHolder(id)
            }
    }
}
