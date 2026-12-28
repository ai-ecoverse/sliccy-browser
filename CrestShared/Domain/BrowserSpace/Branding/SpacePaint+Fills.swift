import Foundation

/// The fills a Space's look is painted with.
extension SpacePaint {
    /// The Space's Background, Accent or Pattern.
    func fill(of well: SpaceWell) -> DrawnFill { wells[well.slot] }

    /// The fill a crest's layers wear from entry `index` of its colors, held
    /// within the entries there are.
    func crestFill(_ index: Int) -> DrawnFill { crestEntries[min(max(index, 0), crestEntries.count - 1)] }
}
