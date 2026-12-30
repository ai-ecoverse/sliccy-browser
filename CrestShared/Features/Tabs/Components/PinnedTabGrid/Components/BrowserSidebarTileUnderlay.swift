import SwiftUI

#if os(macOS)
    /// The Space paints these backgrounds below the list's moving selection.
    /// The actual buttons, status marks and icons stay above it. Anchors follow
    /// the grid without keeping a second set of positions or per-tile views.
    struct BrowserSidebarTileUnderlay: PreferenceKey {
        struct Tile: Identifiable {
            let id: UUID
            let bounds: Anchor<CGRect>
            let accent: Color
            let selected: Bool
            let hovering: Bool
            let emphasized: Bool
        }

        static var defaultValue: [Tile] { [] }

        static func reduce(value: inout [Tile], nextValue: () -> [Tile]) {
            value.append(contentsOf: nextValue())
        }

        @MainActor static func backgrounds(
            _ tiles: [Tile], reading direction: LayoutDirection, reduceMotion: Bool
        ) -> some View {
            let appearance = BrowserDeviceAppearanceStore.shared.tabs
            let animation = CrestMotion.palette.unlessReducingMotion(reduceMotion)
            return GeometryReader { proxy in
                ForEach(tiles) { tile in
                    let rect = proxy[tile.bounds].mirrored(in: proxy.size.width, reading: direction)
                    Color.clear
                        .frame(width: rect.width, height: rect.height)
                        .modifier(
                            BrowserTabAppearanceSurface(
                                appearance: appearance, accent: tile.accent,
                                isPinned: true, isSelected: tile.selected, isHovering: tile.hovering,
                                selectionEmphasis: tile.emphasized)
                        )
                        .modifier(SurfaceToneAppearance())
                        .animation(animation, value: tile.accent)
                        .animation(animation, value: appearance.tintsSelectedPins)
                        .animation(animation, value: appearance.selectedTabStyle)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
#else
    /// Where a pinned tile shows its slice of the selection glide.
    struct BrowserSidebarTileUnderlay: View {
        let tabID: UUID
        let accent: Color

        @Environment(\.browserSidebarSelectionGlide) private var selectionGlide

        var body: some View {
            if let selectionGlide {
                BrowserPinnedTileGlideSlice(
                    glide: selectionGlide, tabID: tabID, accent: accent,
                    cornerRadius: BrowserSidebarMetrics.layerCornerRadius())
            }
        }
    }
#endif
