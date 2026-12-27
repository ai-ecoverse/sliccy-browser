import SwiftUI

/// The parts a saved or open tab's row, or a split's one row, shows while a lift over
/// its middle would make a split or a folder with it: each part pictures what
/// letting go there makes, and the one under the pointer is lit. On the Mac
/// the bubble under the carried favicon names it; under a finger, the part
/// itself does. The parts grow in as the lift reaches
/// the row, and the lit plate glides from part to part. A tab or split that
/// stands as a card shows them on the card, where the core opens them.
///
/// Which parts stand, and which is lit, is resolved by
/// `BrowserSidebarCarryPicture` from the core's drop targets and the measured
/// geometry; this view reads the answer itself, so only it redraws as the
/// pointer moves, never the row it lies over.
struct BrowserSidebarTabDropZones: View {
    // MARK: - Variables

    let state: BrowserSidebarReorderState
    let rowID: BrowserSidebarReorderItemID
    /// How far the row's surface stands in from its bounds on either side.
    var inset: CGFloat = 0
    /// How many layers hold the row, whose surface's corners tighten with
    /// each; the parts' corners follow.
    var depth = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.browserTabCard) private var card

    var body: some View {
        ZStack {
            if let highlight = state.picture.tabDropHighlight, highlight.rowID == rowID {
                Group {
                    if let onCard = highlight.onCard {
                        BrowserSidebarTabDropCardParts(highlight: highlight, onCard: onCard, glide: glide)
                    } else {
                        BrowserSidebarTabDropParts(
                            highlight: highlight, cornerRadius: cornerRadius, glide: glide,
                            namesLitPart: capabilities.supportsTouch)
                    }
                }
                .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
            }
        }
        .animation(
            CrestMotion.selection.unlessReducingMotion(reduceMotion), value: state.picture.tabDropHighlight?.rowID
        )
        .padding(.horizontal, inset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var cornerRadius: CGFloat {
        card?.cornerRadius ?? BrowserSidebarMetrics.layerCornerRadius(depth: depth)
    }

    private var glide: Animation? {
        CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion)
    }
}

/// The ground over a row or a chip, the parts across it and the lit plate,
/// which glides from part to part. The sidebar draws them over the row a lift
/// aims at the middle of, and the tab strip across a bar over such a chip;
/// both leave the lit part's name to the bubble under the carried favicon.
struct BrowserSidebarTabDropParts: View {
    // MARK: - Static Variables

    /// The room between two parts.
    fileprivate static let gap: CGFloat = 3
    /// How far each part stands in from the row's edge.
    fileprivate static let inset: CGFloat = 2

    // MARK: - Variables

    let highlight: BrowserSidebarTabDrop.Highlight
    let cornerRadius: CGFloat
    let glide: Animation?
    /// Whether the lit part carries its name where it has the room.
    var namesLitPart = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        GeometryReader { proxy in
            let count = CGFloat(highlight.parts.count)
            let gap = Self.gap
            let inset = Self.inset
            let width = max(0, (proxy.size.width - inset * 2 - gap * (count - 1)) / count)
            let height = max(0, proxy.size.height - inset * 2)
            let partShape = RoundedRectangle(cornerRadius: max(0, cornerRadius - inset), style: .continuous)
            ZStack(alignment: .topLeading) {
                ForEach(Array(highlight.parts.enumerated()), id: \.offset) { index, _ in
                    BrowserSidebarTabDropPartPlate(shape: partShape, isLit: false)
                        .frame(width: width, height: height)
                        .offset(x: inset + CGFloat(index) * (width + gap), y: inset)
                }
                BrowserSidebarTabDropPartPlate(shape: partShape, isLit: true)
                    .frame(width: width, height: height)
                    .offset(x: inset + CGFloat(highlight.lit) * (width + gap), y: inset)
                    .animation(glide, value: highlight.lit)
                ForEach(Array(highlight.parts.enumerated()), id: \.offset) { index, part in
                    BrowserSidebarTabDropPartLabel(part: part, isLit: index == highlight.lit, isNamed: namesLitPart)
                        .frame(width: width, height: height)
                        .offset(x: inset + CGFloat(index) * (width + gap), y: inset)
                }
            }
        }
        .background { shape.fill(.regularMaterial) }
        .clipShape(shape)
    }
}

/// The parts a rest opened on a card, each where the core places it: a ground
/// within the card's edges, which stay in view as the way past the card, the
/// parts on it and the lit plate, which glides from part to part.
struct BrowserSidebarTabDropCardParts: View {
    // MARK: - Static Variables

    private static let gap = BrowserSidebarTabDropParts.gap
    private static let inset = BrowserSidebarTabDropParts.inset

    // MARK: - Variables

    let highlight: BrowserSidebarTabDrop.Highlight
    let onCard: BrowserSidebarTabDrop.OnCard
    let glide: Animation?

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.browserTabCard) private var card

    private var cornerRadius: CGFloat { card?.cornerRadius ?? BrowserTabCard.cornerRadius }
    /// Where each part stands on the card, from its leading edge and its top.
    private var parts: [CGRect] {
        onCard.parts.map { part in
            let leading =
                layoutDirection == .rightToLeft ? onCard.card.maxX - part.maxX : part.minX - onCard.card.minX
            return CGRect(x: leading, y: part.minY - onCard.card.minY, width: part.width, height: part.height)
        }
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let parts = parts
        let ground = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let plate = RoundedRectangle(cornerRadius: cornerRadius - Self.inset, style: .continuous)
        ZStack(alignment: .topLeading) {
            placed(ground.fill(.regularMaterial), at: parts.reduce(.null) { $0.union($1) })
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                placed(BrowserSidebarTabDropPartPlate(shape: plate, isLit: false), at: inside(part))
            }
            if parts.indices.contains(highlight.lit) {
                placed(
                    BrowserSidebarTabDropPartPlate(shape: plate, isLit: true), at: inside(parts[highlight.lit])
                )
                .animation(glide, value: highlight.lit)
            }
            ForEach(Array(zip(highlight.parts, parts).enumerated()), id: \.offset) { index, part in
                placed(
                    BrowserSidebarTabDropPartLabel(part: part.0, isLit: index == highlight.lit, isNamed: true),
                    at: inside(part.1))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Actions - Placing

    private func placed(_ view: some View, at frame: CGRect) -> some View {
        view
            .frame(width: max(frame.width, 0), height: max(frame.height, 0))
            .offset(x: frame.minX, y: frame.minY)
    }

    /// Where the plate of a part at `part` stands: half the room between two
    /// parts further in on every side.
    private func inside(_ part: CGRect) -> CGRect {
        part.insetBy(dx: Self.gap / 2, dy: Self.gap / 2)
    }
}

/// The plate a part stands on: faint while the pointer is elsewhere, and in
/// the drop indicator's color where it is lit.
struct BrowserSidebarTabDropPartPlate<PlateShape: InsettableShape>: View {
    // MARK: - Static Variables

    /// How strongly the lit part wears the drop indicator's color, and how
    /// heavy its edge is.
    private static var litFillOpacity: Double { 0.22 }
    private static var litLineWidth: CGFloat { 1.5 }

    // MARK: - Variables

    let shape: PlateShape
    let isLit: Bool

    var body: some View {
        if isLit {
            shape
                .fill(CrestColor.dropIndicator.opacity(Self.litFillOpacity))
                .overlay { shape.strokeBorder(CrestColor.dropIndicator, lineWidth: Self.litLineWidth) }
        } else {
            shape
                .fill(Color.primary.opacity(CrestOpacity.hover))
                .overlay { shape.strokeBorder(CrestColor.subtleBorder, lineWidth: CrestLayout.hairline) }
        }
    }
}

/// What a part makes, pictured, and named while lit where the part has the
/// room and `isNamed` asks for it.
struct BrowserSidebarTabDropPartLabel: View {
    let part: BrowserSidebarTabDrop.Part
    let isLit: Bool
    let isNamed: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: CrestSpacing.small) {
                BrowserSidebarTabDropPartPicture(part: part)
                if isLit && isNamed {
                    Text(part.label.text)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            BrowserSidebarTabDropPartPicture(part: part)
        }
        .foregroundStyle(.primary)
        .opacity(isLit ? 1 : 0.7)
    }
}

/// What a part makes: the carried tab, filled, where it lands beside the
/// split's tabs, the tabs on each side of it drawn as one block so the
/// picture shows one place to land; or a folder.
struct BrowserSidebarTabDropPartPicture: View {
    // MARK: - Static Variables

    /// How wide one tab's pane is, and how far apart the blocks stand.
    private static let paneWidth: CGFloat = 7
    private static let paneGap: CGFloat = 2

    // MARK: - Variables

    let part: BrowserSidebarTabDrop.Part

    /// How many of the split's tabs stand before the carried one, and after.
    private var before: Int { part.carriedSlot }
    private var after: Int { max(0, part.slots - part.carriedSlot - 1) }

    var body: some View {
        if part.makesFolder {
            Image(systemName: "folder.badge.plus")
                .imageScale(.medium)
        } else {
            HStack(spacing: Self.paneGap) {
                if before > 0 { block(spanning: before, isCarried: false) }
                block(spanning: 1, isCarried: true)
                if after > 0 { block(spanning: after, isCarried: false) }
            }
            .padding(2.5)
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.85), lineWidth: 1.2)
            }
        }
    }

    // MARK: - Actions - Drawing

    /// A block as wide as `count` panes, filled where it is the carried tab.
    private func block(spanning count: Int, isCarried: Bool) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(Color.primary.opacity(isCarried ? 1 : 0.3))
            .frame(width: Self.paneWidth * CGFloat(count) + Self.paneGap * CGFloat(count - 1), height: 8)
    }
}
