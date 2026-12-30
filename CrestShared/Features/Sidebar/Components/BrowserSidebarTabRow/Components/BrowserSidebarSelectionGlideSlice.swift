import SwiftUI

/// The moving selection as it shows through one layer of the sidebar, and
/// nothing at rest.
///
/// A folder's or a pinned tile's surface would hide a selection drawn behind
/// the page, so each lays a slice of its own over its surface, clipped to its
/// shape. Every slice draws the selection at the same place in the window, so
/// together they read as one surface under the icons and titles.
struct BrowserSidebarSelectionGlideSlice: View {
    // MARK: - Variables

    let glide: BrowserSidebarSelectionGlide

    // MARK: - Body

    var body: some View {
        if let pose = glide.pose {
            let shift = glide.scrollShift
            GeometryReader { proxy in
                let origin = proxy.frame(in: BrowserSidebarReorderSpace.globalSpace).origin
                // Keep both finishes on the same moving frame. Changing the
                // pin tint in place leaves a fading patch at the old size.
                ZStack {
                    surface(pose, pinned: false).opacity(pose.isPinned ? 0 : 1)
                    surface(pose, pinned: true).opacity(pose.isPinned ? 1 : 0)
                }
                .geometryGroup()
                .frame(width: pose.frame.width, height: pose.frame.height)
                .offset(x: pose.frame.minX, y: pose.frame.minY)
                // The list's scroll, and where this slice lies as it scrolls
                // along, are an offset of their own. One shared with the pose
                // would end its spring at each step of a scroll.
                .offset(x: shift.width - origin.x, y: shift.height - origin.y)
            }
            // Frames in the window are physical, and an offset follows the
            // layout direction.
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.identity)
        }
    }

    private func surface(_ pose: BrowserSidebarSelectionGlide.Pose, pinned: Bool) -> some View {
        Color.clear.modifier(
            BrowserTabAppearanceSurface(
                appearance: BrowserDeviceAppearanceStore.shared.tabs, accent: pose.accent,
                isPinned: pinned, isSelected: true, isHovering: false,
                cornerRadius: pose.cornerRadius)
        )
    }
}

/// A pinned tile's part in the moving selection: the slice over the tile's
/// resting surface, and where the tile lies and the accent it wears there.
/// Tiles stand above the scrolling list, so a scroll never measures one.
struct BrowserPinnedTileGlideSlice: View {
    // MARK: - Variables

    let glide: BrowserSidebarSelectionGlide
    let tabID: UUID
    let accent: Color
    let cornerRadius: CGFloat

    /// What the glide knows of this tile, for as long as it is on screen.
    @State private var tile = BrowserSidebarSelectionGlide.Tile()

    // MARK: - Body

    var body: some View {
        Color.clear
            .overlay { BrowserSidebarSelectionGlideSlice(glide: glide) }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            } action: { frame in
                tile.frame = frame
            }
            .onChange(of: accent, initial: true) { _, accent in
                tile.accent = accent
            }
            .onAppear { glide.add(tile, of: tabID) }
            .onChange(of: tabID) { previous, current in
                glide.remove(tile, of: previous)
                glide.add(tile, of: current)
            }
            .onDisappear { glide.remove(tile, of: tabID) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
