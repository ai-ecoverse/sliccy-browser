import SwiftUI

/// The lane a Space picker scrolls its Spaces in, as the native scroll view
/// has it. Where a platform moves that view itself, to keep the lane with the
/// pages, it reads the lane here after each move, since what SwiftUI last
/// heard of it can be from before the move. The arrows move the lane the same
/// way there: SwiftUI returns a lane it scrolled to where it last sent it
/// once a new Space widens it.
@MainActor
@Observable
final class SpacePickerLane {
    // MARK: - Variables

    /// Which Spaces the lane hides at each end, or nil where the platform
    /// leaves it to SwiftUI to say.
    private(set) var overflow: BrowserSpacePickerOverflow?
    /// What moves the lane, or nil where the platform leaves it to SwiftUI.
    @ObservationIgnored weak var mover: (any SpacePickerLaneMover)?

    // MARK: - Actions - Reading

    /// Takes the lane's `overflow` as it is now. A lane that scrolled without
    /// hiding another Space tells no one.
    func read(_ overflow: BrowserSpacePickerOverflow) {
        guard overflow != self.overflow else { return }
        self.overflow = overflow
    }
}

/// The native view that moves a Space picker's lane.
@MainActor
protocol SpacePickerLaneMover: AnyObject {
    /// Scrolls the lane until the Space at `index` stands at its `edge`.
    func bring(_ index: Int, to edge: HorizontalEdge, animation: Animation?)
}

extension EnvironmentValues {
    /// The lane the Space picker here scrolls in, or nil for one that never
    /// scrolls.
    @Entry var spacePickerLane: SpacePickerLane? = nil
}
