import CoreGraphics

/// What a small picture of a window shows for one layout: where its page
/// stands, and a few marks for what its sides and bars hold, in the window's
/// own points.
@MainActor
struct MobileLayoutPicture {
    // MARK: - Types

    /// What stands for one piece: how much room it takes, and the cells drawn
    /// in that room. No width or height shares what the others leave.
    fileprivate struct Mark {
        var width: CGFloat?
        var height: CGFloat? = line
        var columns = 1
        /// The size of a cell, which fills its column without a width.
        var cell: (width: CGFloat?, height: CGFloat) = (22, 22)
        var gap: CGFloat = 10
        /// The most rows of cells drawn, however much room is left.
        var mostRows = Int.max

        /// The height of one line of buttons, or of one row of a bar.
        static let line: CGFloat = 44
        static let nothing = Mark(columns: 0)

        /// What stands for the open tabs down a side, in each look.
        static let openTabs: [OpenTabsLook: Mark] = [
            .rows: Mark(height: nil, cell: (nil, 18), gap: 24),
            .grid: Mark(height: nil, columns: 2, cell: (nil, 110), gap: 14),
            .stack: Mark(height: nil, cell: (nil, 84), gap: 14),
            .deck: Mark(height: nil, cell: (170, 250), mostRows: 1),
        ]
    }

    /// Where a piece is pictured, which decides how it is marked.
    fileprivate enum Form {
        case bar
        case rail
        case side
    }

    private struct Marker: LayoutPieceRoleVisitor {
        let form: Form
        let look: OpenTabsLook

        func windowControls() -> Mark { Mark(width: 0, columns: 0) }
        func command() -> Mark { Mark(width: form == .rail ? nil : Mark.line) }
        func spaceSelector() -> Mark { command() }
        func emptyRoom() -> Mark { Mark(height: nil, columns: 0) }

        func addressField() -> Mark {
            form == .rail ? command() : Mark(cell: (nil, 34))
        }

        func pinnedTiles() -> Mark {
            switch form {
            case .bar: Mark(width: 130, columns: 3, cell: (nil, 30))
            case .rail: Mark(height: 100, cell: (30, 30), gap: 14)
            case .side: Mark(height: 100, columns: 3, cell: (nil, 40))
            }
        }

        func pinnedCells() -> Mark { pinnedTiles() }

        func tabList() -> Mark {
            switch form {
            case .bar: Mark(columns: 4, cell: (nil, 30))
            case .rail: Mark(height: nil, cell: (26, 26), gap: 16)
            case .side: Mark.openTabs[look] ?? .nothing
            }
        }

        func spaceSwitcher() -> Mark {
            form == .rail
                ? Mark(height: 120, cell: (24, 24), gap: 16) : Mark(width: 130, columns: 3, cell: (24, 24))
        }

        func widgetDeck() -> Mark {
            switch form {
            case .bar: Mark(width: 170, cell: (nil, 34))
            case .rail: command()
            case .side: Mark(height: 64, cell: (nil, 56))
            }
        }
    }

    // MARK: - Static Variables

    private static let margin: CGFloat = 10
    private static let inset: CGFloat = 12
    private static let head: CGFloat = 28
    /// Whether the column the system draws lies over the window it is of.
    /// visionOS hangs it under the window, where a picture of the window alone
    /// leaves it out.
    private static let columnLiesOverWindow: Bool = {
        #if os(visionOS)
            false
        #else
            true
        #endif
    }()

    // MARK: - Variables

    let page: CGRect
    private(set) var marks: [CGRect] = []

    // MARK: - Initializers

    /// Pictures `layout`. `columnAcross` is the side whose buttons the system
    /// lays along the top of an upright window instead, over everything else.
    init(of layout: DeviceLayout, look: OpenTabsLook, in window: CGSize, columnAcross: LayoutEdge? = nil) {
        let map = MobileLayoutMap(layout: layout)
        let bars = LayoutEdge.all.filter { !$0.isSide }
        let extent = { (edge: LayoutEdge) in edge == columnAcross ? 0 : map.extent(of: edge) }
        let (leading, trailing) = (extent(.leading), extent(.trailing))
        // Bars start under the clock, as the sides do.
        let clock = map.isOpen(.top) ? Self.head : 0
        let above = columnAcross == nil || !Self.columnLiesOverWindow ? clock : MobileLayoutBar.rowHeight
        let depth = { (edge: LayoutEdge) in map.extent(of: edge) * MobileLayoutBar.rowHeight }
        let top = above + max(depth(.top), Self.margin)
        let bottom = max(depth(.bottom), Self.margin)
        let left = max(leading, Self.margin)
        let right = max(trailing, Self.margin)
        page = CGRect(
            x: left, y: top, width: max(0, window.width - left - right), height: max(0, window.height - top - bottom))

        if let columnAcross, Self.columnLiesOverWindow {
            let buttons = map.lines(along: columnAcross).flatMap(\.entries).map {
                mark(for: $0, form: .bar, look: look)
            }.filter { $0.columns > 0 }
            let width = CGFloat(buttons.count) * Mark.line
            line(
                buttons,
                in: CGRect(x: (window.width - width) / 2, y: 0, width: width, height: MobileLayoutBar.rowHeight))
        }
        for edge in LayoutEdge.all where edge.isSide && extent(edge) > 0 {
            let isLeading = edge.inward.x > 0
            let room = CGRect(
                x: isLeading ? 0 : page.maxX, y: max(above, Self.head), width: isLeading ? leading : trailing,
                height: max(0, window.height - max(above, Self.head))
            ).insetBy(dx: map.isRail(edge) ? 0 : Self.inset, dy: 0)
            stack(map.lines(along: edge), in: room, isRail: map.isRail(edge), look: look)
        }
        for edge in bars where map.isOpen(edge) {
            for (number, row) in map.lines(along: edge).enumerated() {
                let y = (edge.inward.y > 0 ? above : page.maxY) + CGFloat(number) * MobileLayoutBar.rowHeight
                line(
                    row.entries.map { mark(for: $0, form: .bar, look: look) },
                    in: CGRect(x: page.minX, y: y, width: page.width, height: MobileLayoutBar.rowHeight))
            }
        }
    }

    // MARK: - Actions - Marking

    private func mark(for entry: MobileLayoutMap.Entry, form: Form, look: OpenTabsLook) -> Mark {
        entry.piece?.kind.role.visit(with: Marker(form: form, look: look)) ?? .nothing
    }

    /// Marks the lines down a side. A rail stands what shares a row one under
    /// the other.
    private mutating func stack(_ lines: [MobileLayoutMap.Line], in room: CGRect, isRail: Bool, look: OpenTabsLook) {
        let marks = lines.map { line in
            line.entries.map { mark(for: $0, form: isRail ? .rail : .side, look: look) }
        }
        let rows = isRail ? marks.flatMap { $0.map { [$0] } } : marks
        let heights = rows.map(height(of:))
        let shared = share(of: room.height, among: heights)
        var y = room.minY
        for (row, height) in zip(rows, heights) {
            line(row, in: CGRect(x: room.minX, y: y, width: room.width, height: height ?? shared))
            y += height ?? shared
        }
    }

    /// How tall a row is, or nil for one that shares what the others leave.
    /// Empty room beside other pieces only holds them apart.
    private func height(of row: [Mark]) -> CGFloat? {
        let standing = row.filter { $0.columns > 0 }
        let judged = standing.isEmpty ? row : standing
        return judged.contains { $0.height == nil } ? nil : judged.compactMap(\.height).max() ?? 0
    }

    /// Marks what stands side by side in `room`.
    private mutating func line(_ row: [Mark], in room: CGRect) {
        let shared = share(of: room.width, among: row.map(\.width))
        var x = room.minX
        for mark in row {
            let width = mark.width ?? shared
            cells(of: mark, in: CGRect(x: x, y: room.minY, width: width, height: room.height))
            x += width
        }
    }

    private mutating func cells(of mark: Mark, in room: CGRect) {
        guard mark.columns > 0 else { return }
        let column = room.width / CGFloat(mark.columns)
        let pitch = mark.cell.height + mark.gap
        let rows = min(mark.mostRows, max(1, Int((room.height + mark.gap) / pitch)))
        // A few cells stand in the middle of their line; many fill down.
        let tall = CGFloat(rows) * pitch - mark.gap
        let y = room.minY + (mark.height == nil ? 0 : max(0, (room.height - tall) / 2))
        for number in 0..<rows * mark.columns {
            let width = mark.cell.width ?? max(0, column - mark.gap / 2)
            let across = CGFloat(number % mark.columns) * column + (column - width) / 2
            marks.append(
                CGRect(
                    x: room.minX + across, y: y + CGFloat(number / mark.columns) * pitch, width: width,
                    height: mark.cell.height))
        }
    }

    /// What each without a size of its own gets of `room`.
    private func share(of room: CGFloat, among sizes: [CGFloat?]) -> CGFloat {
        let sharing = sizes.filter { $0 == nil }.count
        return max(0, room - sizes.compactMap(\.self).reduce(0, +)) / CGFloat(max(1, sharing))
    }
}
