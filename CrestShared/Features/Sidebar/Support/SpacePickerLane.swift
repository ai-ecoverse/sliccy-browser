import SwiftUI

/// The lane a Space picker scrolls its Spaces in, as the native scroll view
/// has it. Where a platform moves that view itself, to keep the lane with the
/// pages, it reads the lane here after each move, since what SwiftUI last
/// heard of it can be from before the move.
@MainActor
@Observable
final class SpacePickerLane {
    // MARK: - Variables

    /// How far the lane fades at each end, or nil where the platform leaves
    /// it to SwiftUI to say.
    private(set) var overflow: BrowserSpacePickerOverflow?

    // MARK: - Actions - Reading

    /// Takes the lane's `overflow` as it is now. A lane that scrolled with
    /// both its ends well hidden tells no one.
    func read(_ overflow: BrowserSpacePickerOverflow) {
        guard overflow != self.overflow else { return }
        self.overflow = overflow
    }
}

extension EnvironmentValues {
    /// The lane the Space picker here scrolls in, or nil for one that never
    /// scrolls.
    @Entry var spacePickerLane: SpacePickerLane? = nil
}
