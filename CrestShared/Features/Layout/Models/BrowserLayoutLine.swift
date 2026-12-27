import Foundation

/// Items that stand side by side across a wide side, each over the columns it
/// takes.
struct BrowserLayoutLine: Identifiable {
    // MARK: - Types

    /// An item of the line: the first of the side's columns it stands over,
    /// counting from zero, and how many it takes.
    struct Place: Identifiable {
        let item: LayoutItem
        let id: UUID
        let first: Int
        let columns: Int
    }

    // MARK: - Variables

    let places: [Place]
    /// The share of what a wide side has left the line takes beside the other
    /// lines that grow.
    var weight = 1
    /// Whether the line is a row's band across the side, which keeps the room
    /// round its cells itself.
    var isBand = false

    var id: UUID { places[0].id }

    // MARK: - Actions - Reading

    /// Whether the line is one item across the side's whole width, as every
    /// line was before pieces took part of it.
    func isWhole(of columns: Int) -> Bool {
        places.count == 1 && places[0].first == 0 && places[0].columns >= columns
    }

    /// `items` down a side `columns` columns across, in lines, as `core` lines
    /// them: each alone down a rail, and down a wide side, the pieces narrower
    /// than it beside one another over its columns.
    @MainActor static func lines(of items: [LayoutItem], columns: Int, inRail: Bool, core: CrestCore) -> [Self] {
        let byID = Dictionary(items.map { ($0.lineID, $0) }, uniquingKeysWith: { first, _ in first })
        guard let lined = try? core.query(LineSide(items: items, columns: columns, inRail: inRail)) else {
            return items.map { Self(places: [.init(item: $0, id: $0.lineID, first: 0, columns: columns)]) }
        }
        return lined.lines.compactMap { line in
            let places: [Place] = line.places.compactMap { place in
                byID[place.itemID].map { .init(item: $0, id: place.itemID, first: place.first, columns: place.columns) }
            }
            return places.isEmpty ? nil : Self(places: places, weight: line.weight, isBand: line.isBand)
        }
    }
}

extension LayoutItem {
    /// The identity it keeps wherever it moves, for a list that keeps each
    /// line's view with its line.
    var lineID: UUID {
        switch self {
        case .layoutPiece(let piece): piece.id
        case .layoutRow(let row): row.id
        case .layoutKeptItem(let item): item.id
        }
    }
}
