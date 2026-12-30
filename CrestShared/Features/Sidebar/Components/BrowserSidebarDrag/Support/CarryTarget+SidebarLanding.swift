import Foundation

extension CarryInsert {
    // MARK: - Variables

    var insertion: CarryInsert? { self }

    var splitInsertion: CarryIntoSplit? { nil }

    /// A lift let go among a list's rows settles into the room they open.
    var landsOnSurface: Bool { false }

    var surfaceZone: CarryZoneTarget? { nil }
}

extension CarryIntoFolder {
    // MARK: - Variables

    var insertion: CarryInsert? { nil }

    var splitInsertion: CarryIntoSplit? { nil }

    /// A lift let go into a folder glides into the folder's row and fades.
    var landsOnSurface: Bool { true }

    var surfaceZone: CarryZoneTarget? { .carryFolderZone(CarryFolderZone(folderID: folderID)) }
}

extension CarryIntoSplit {
    // MARK: - Variables

    var insertion: CarryInsert? { nil }

    var splitInsertion: CarryIntoSplit? { self }

    var landsOnSurface: Bool { false }

    var surfaceZone: CarryZoneTarget? { nil }
}

extension CarryOnSpace {
    // MARK: - Variables

    var insertion: CarryInsert? { nil }

    var splitInsertion: CarryIntoSplit? { nil }

    /// A lift let go on a Space glides into its segment and fades.
    var landsOnSurface: Bool { true }

    var surfaceZone: CarryZoneTarget? { .carrySpaceZone(CarrySpaceZone(spaceID: spaceID)) }
}

extension CarryOnSaved {
    // MARK: - Variables

    var insertion: CarryInsert? { nil }

    var splitInsertion: CarryIntoSplit? { nil }

    /// A lift let go on the place that saves it glides in there and fades, for
    /// its new row may not be in view.
    var landsOnSurface: Bool { true }

    var surfaceZone: CarryZoneTarget? { .carrySavedZone(CarrySavedZone()) }
}

extension CarryOnTab {
    // MARK: - Variables

    var insertion: CarryInsert? { nil }

    var splitInsertion: CarryIntoSplit? { nil }

    /// A lift let go around a tab glides into the part it lit and fades.
    var landsOnSurface: Bool { true }

    var surfaceZone: CarryZoneTarget? { nil }
}

extension CarryTarget {
    // MARK: - Variables

    /// The landing among a list's rows, or nil for any other.
    var insertion: CarryInsert? {
        switch self {
        case .carryInsert(let target): target.insertion
        case .carryIntoFolder(let target): target.insertion
        case .carryIntoSplit(let target): target.insertion
        case .carryOnSpace(let target): target.insertion
        case .carryOnSaved(let target): target.insertion
        case .carryOnTab(let target): target.insertion
        }
    }

    /// The slot among the page's cards the lift joins, or nil.
    var splitInsertion: CarryIntoSplit? {
        switch self {
        case .carryInsert(let target): target.splitInsertion
        case .carryIntoFolder(let target): target.splitInsertion
        case .carryIntoSplit(let target): target.splitInsertion
        case .carryOnSpace(let target): target.splitInsertion
        case .carryOnSaved(let target): target.splitInsertion
        case .carryOnTab(let target): target.splitInsertion
        }
    }

    /// Whether a lift let go here glides into a surface that stands
    /// already, a folder, a Space or the part of a tab's row, and fades
    /// there, rather than settling into a row that opens for it.
    var landsOnSurface: Bool {
        switch self {
        case .carryInsert(let target): target.landsOnSurface
        case .carryIntoFolder(let target): target.landsOnSurface
        case .carryIntoSplit(let target): target.landsOnSurface
        case .carryOnSpace(let target): target.landsOnSurface
        case .carryOnSaved(let target): target.landsOnSurface
        case .carryOnTab(let target): target.landsOnSurface
        }
    }

    /// The zone whose surface a lift let go here glides into where the core
    /// names no row for it, or nil.
    var surfaceZone: CarryZoneTarget? {
        switch self {
        case .carryInsert(let target): target.surfaceZone
        case .carryIntoFolder(let target): target.surfaceZone
        case .carryIntoSplit(let target): target.surfaceZone
        case .carryOnSpace(let target): target.surfaceZone
        case .carryOnSaved(let target): target.surfaceZone
        case .carryOnTab(let target): target.surfaceZone
        }
    }
}
