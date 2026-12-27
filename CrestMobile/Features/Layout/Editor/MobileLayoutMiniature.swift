import SwiftUI

/// A small picture of the window a layout makes, in its own proportions: the
/// Space's colors, the page on them, and a few marks for what each side and
/// bar holds.
struct MobileLayoutMiniature: View {
    // MARK: - Static Variables

    private static let markOpacity = 0.5
    nonisolated private static let leastMark: CGFloat = 1.5
    private static let pageRadius: CGFloat = 3

    // MARK: - Variables

    let layout: DeviceLayout
    let look: OpenTabsLook
    let space: SpaceModel?
    /// The window the picture is of.
    let window: CGSize
    /// The side whose buttons the system lays along the window's top instead.
    var columnAcross: LayoutEdge?

    // MARK: - Actions - Drawing

    var body: some View {
        let picture = MobileLayoutPicture(of: layout, look: look, in: window, columnAcross: columnAcross)
        Canvas { context, size in
            let scale = size.width / max(window.width, 1)
            let page = Path(roundedRect: Self.scaled(picture.page, by: scale), cornerRadius: Self.pageRadius)
            context.fill(page, with: .color(CrestBrandTheme.canvas))
            var marks = Path()
            for mark in picture.marks {
                let mark = Self.scaled(mark, by: scale)
                marks.addRoundedRect(
                    in: mark, cornerSize: CGSize(width: Self.leastMark, height: Self.leastMark), style: .continuous)
            }
            context.opacity = Self.markOpacity
            context.fill(marks, with: .foreground)
        }
        .aspectRatio(max(window.width, 1) / max(window.height, 1), contentMode: .fit)
        .background { BrowserWindowAtmosphere(space: space) }
        // The marks take the Space's ink, not the labels of the card they
        // stand on.
        .modifier(SpaceForegroundBlend(spaces: space.map { [$0] } ?? [], selectedSpaceID: space?.id))
        .modifier(SpaceColorScheme(space: space))
        .accessibilityHidden(true)
    }

    nonisolated private static func scaled(_ rect: CGRect, by scale: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX * scale, y: rect.minY * scale, width: max(leastMark, rect.width * scale),
            height: max(leastMark, rect.height * scale))
    }
}
