import SwiftUI

/// The tab chip of a strip the pointer is over, which wears a plate, so the
/// hairlines beside it go. Only they read it, so crossing the chips redraws
/// nothing else of the strip.
@MainActor
@Observable
final class BrowserLayoutStripHover {
    // MARK: - Variables

    private(set) var chipID: UUID?

    // MARK: - Mutators

    /// The pointer came onto the chip `id`, or left it.
    func pointer(isOver: Bool, chip id: UUID) {
        if isOver {
            chipID = id
        } else if chipID == id {
            chipID = nil
        }
    }
}
