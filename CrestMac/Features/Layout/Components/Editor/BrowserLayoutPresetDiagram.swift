import SwiftUI

/// A small picture of the window a layout makes: its sides and its bars in
/// the Space's colours, in proportion, round the page in the canvas's, with
/// a mark in the Space's ink for what each holds, so the address field, the
/// tabs and the buttons read where they stand.
struct BrowserLayoutPresetDiagram: View {
    // MARK: - Static Variables

    /// The window width the picture stands for, which a side's width is a
    /// share of.
    private static let windowWidth: CGFloat = 1280
    /// How tall each bar row draws, of the picture's height, and at least.
    private static let rowShare: CGFloat = 0.1
    private static let leastRow: CGFloat = 7
    /// The room left at each end of a side's and a bar's marks.
    private static let markInset: CGFloat = 3
    /// The thickness of a mark's line.
    private static let stroke = BrowserLayoutDiagramDot.stroke

    // MARK: - Variables

    let layout: DeviceLayout
    /// The Space whose colours the window wears, or nil for none.
    let space: SpaceModel?

    // MARK: - Actions - Presentation

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let plan = BrowserLayoutPlan(editing: layout)
            let leading = plan.primary?.edge == .leading ? plan.primary : plan.secondary
            let trailing = plan.primary?.edge == .trailing ? plan.primary : plan.secondary
            HStack(spacing: 0) {
                if let leading { side(leading, in: size) }
                VStack(spacing: 0) {
                    if let top = plan.top { bar(top, in: size) }
                    RoundedRectangle(cornerRadius: max(3, size.height * 0.04), style: .continuous)
                        .fill(CrestBrandTheme.canvas)
                        .padding(max(2.5, size.height * 0.03))
                    if let bottom = plan.bottom { bar(bottom, in: size) }
                }
                if let trailing { side(trailing, in: size) }
            }
            // A side holding more than the picture's height leaves the
            // rest out, never stretching the picture.
            .frame(width: size.width, height: size.height, alignment: .top)
            .overlay(alignment: .topLeading) { lights(in: size) }
            .background { BrowserWindowAtmosphere(space: space) }
            // The marks take their levels from the Space's ink, not the
            // tray's labels.
            .modifier(SpaceForegroundBlend(spaces: space.map { [$0] } ?? [], selectedSpaceID: space?.id))
            .modifier(SpaceColorScheme(space: space))
            .clipShape(RoundedRectangle(cornerRadius: CrestRadius.compact - 2, style: .continuous))
        }
        .accessibilityHidden(true)
    }

    /// A side, as wide as its share of the window: its items down it, or a
    /// rail's icons. A row holding more than the side's width leaves the rest
    /// out at its end.
    private func side(_ side: BrowserLayoutPlan.Side, in size: CGSize) -> some View {
        let width = max(8, CGFloat(side.region.extent) / Self.windowWidth * size.width)
        return VStack(alignment: .leading, spacing: 2.5) {
            ForEach(BrowserLayoutPlan.placed(Array(side.region.items.prefix(6)))) { placed in
                if let row = BrowserLayoutPlan.row(placed.item) {
                    marks(of: row).frame(height: Self.stroke + 1)
                } else if let piece = BrowserLayoutPlan.pieces(in: placed.item).first {
                    columnMark(piece.kind, isRail: side.isRail)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, max(8, size.height * 0.14))
        .frame(width: max(0, width - 2 * Self.markInset), height: size.height, alignment: .topLeading)
        .padding(.horizontal, Self.markInset)
        .clipped()
    }

    /// A bar, a band of rows across the page's top or bottom.
    private func bar(_ bar: BrowserLayoutPlan.Bar, in size: CGSize) -> some View {
        VStack(spacing: 0) {
            ForEach(bar.rows) { row in
                marks(of: row)
                    .padding(.horizontal, Self.markInset)
                    .frame(height: max(Self.leastRow, size.height * Self.rowShare))
            }
        }
    }

    /// The pieces of a row, side by side.
    private func marks(of row: LayoutRow) -> some View {
        HStack(spacing: 2) {
            ForEach(BrowserLayoutPlan.pieces(in: .layoutRow(row)), id: \.id) { piece in
                rowMark(piece)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// A piece across a row, as its component marks it: the field and the
    /// tabs as long marks, a gap for room, and a button as a dot. A group has
    /// a dot for each of its buttons, closer than those of two pieces.
    @ViewBuilder private func rowMark(_ piece: LayoutPiece) -> some View {
        if piece.isGroup {
            HStack(spacing: 1) {
                ForEach(piece.buttons, id: \.id) { _ in dot }
            }
        } else {
            BrowserLayoutComponentRegistry(piece.kind, .rowMark)
        }
    }

    /// A piece down a side: the field and the title as lines, the pinned
    /// tabs as tiles, the tabs as a list, and anything else as a dot, as a
    /// rail draws all of them.
    @ViewBuilder private func columnMark(_ kind: LayoutPieceKind, isRail: Bool) -> some View {
        if isRail || kind.isConditional {
            dot.frame(maxWidth: .infinity)
        } else {
            BrowserLayoutComponentRegistry(kind, .columnMark)
        }
    }

    /// A button as a dot.
    private var dot: some View {
        BrowserLayoutDiagramDot()
    }

    /// The window's buttons in its top corner, in proportion to the
    /// picture.
    private func lights(in size: CGSize) -> some View {
        let light = max(3, size.height * 0.045)
        return HStack(spacing: light / 2) {
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(.tertiary).frame(width: light, height: light)
            }
        }
        .padding(light + 1)
    }
}
