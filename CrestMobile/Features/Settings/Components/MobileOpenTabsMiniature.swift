import SwiftUI

/// A small drawing of how a look shows a Space's open tabs: a few boxes on the
/// Space's colors, one for each tab.
struct MobileOpenTabsMiniature: View {
    // MARK: - Types

    /// One tab of a drawing, in points of a drawing at its full size.
    private struct Box {
        /// A tab other than the one the drawing is about.
        static let quietOpacity = 0.7

        let frame: CGRect
        let cornerRadius: CGFloat
        var opacity = 1.0
    }

    // MARK: - Static Variables

    static let size = CGSize(width: 66, height: 92)
    private static let boxOpacity: [ColorScheme: Double] = [.light: 0.95, .dark: 0.26]
    private static let shadow = Color(.sRGB, red: 12 / 255, green: 18 / 255, blue: 30 / 255, opacity: 0.24)

    /// The boxes of each look, the ones in front last.
    private static let boxes: [OpenTabsLook: [Box]] = [
        .rows: [10, 26, 42, 58, 74].map { y in
            Box(
                frame: CGRect(x: 8, y: y, width: 50, height: 12), cornerRadius: 4,
                opacity: y == 10 ? 1 : Box.quietOpacity)
        },
        .grid: [CGPoint(x: 8, y: 10), CGPoint(x: 35, y: 10), CGPoint(x: 8, y: 48), CGPoint(x: 35, y: 48)].map {
            Box(frame: CGRect(origin: $0, size: CGSize(width: 23, height: 34)), cornerRadius: 5)
        },
        .stack: [10, 26, 42, 58].map { y in
            Box(frame: CGRect(x: 8, y: y, width: 50, height: 50), cornerRadius: 6)
        },
        .deck: [
            Box(frame: CGRect(x: -24, y: 20, width: 32, height: 54), cornerRadius: 6, opacity: Box.quietOpacity),
            Box(frame: CGRect(x: 58, y: 20, width: 32, height: 54), cornerRadius: 6, opacity: Box.quietOpacity),
            Box(frame: CGRect(x: 13, y: 16, width: 40, height: 62), cornerRadius: 7),
        ],
    ]

    // MARK: - Variables

    let look: OpenTabsLook
    /// The colors the boxes lie on.
    let paint: SpacePaint?

    @Environment(\.colorScheme) private var colorScheme

    /// The scheme the Space's own list draws in here.
    private var scheme: ColorScheme { paint?.colorScheme(over: colorScheme) ?? colorScheme }

    private var ground: AnyShapeStyle {
        paint?.fill(of: .background).style ?? AnyShapeStyle(SpaceBranding.fallbackColor.color)
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            drawing
                .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
                .environment(\.layoutDirection, .leftToRight)
                .flipsForRightToLeftLayoutDirection(true)
                .scaleEffect(geometry.size.width / Self.size.width, anchor: .topLeading)
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .frame(maxWidth: Self.size.width)
        .background(ground)
        .clipShape(
            .rect(cornerRadius: CrestSelectableCardDensity.miniature.cornerRadius ?? 0, style: .continuous)
        )
        .accessibilityHidden(true)
    }

    private var drawing: some View {
        let boxes = Self.boxes[look] ?? []
        return ZStack(alignment: .topLeading) {
            ForEach(boxes.indices, id: \.self) { index in
                let box = boxes[index]
                RoundedRectangle(cornerRadius: box.cornerRadius, style: .continuous)
                    .fill(.white.opacity((Self.boxOpacity[scheme] ?? 1) * box.opacity))
                    .shadow(color: Self.shadow, radius: 2, y: 1)
                    .frame(width: box.frame.width, height: box.frame.height)
                    .offset(x: box.frame.minX, y: box.frame.minY)
            }
        }
    }
}
