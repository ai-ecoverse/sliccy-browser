import SwiftUI

/// The buttons a run of a layout, such as a bar or a sidebar's row, leaves
/// out while what they do can't run. A button dims at once, and the run takes
/// its new shape only while nobody uses it: with the pointer, any press and
/// keyboard focus all outside it, so no button moves or goes from under a
/// person's hand, nor comes in beside it.
@MainActor @Observable
final class BrowserLayoutHiddenButtons {
    // MARK: - Variables

    /// The buttons that are out of the run now, by the identity the layout
    /// gives each.
    private(set) var ids: Set<UUID> = []
    /// The buttons that would be out, or nil before the run first knows.
    @ObservationIgnored private var wanted: Set<UUID>?
    /// Where the pointer and its presses are heard over the run.
    @ObservationIgnored weak var attention: BrowserLayoutAttentionView?
    /// Whether keyboard focus is in the run.
    @ObservationIgnored var holdsFocus = false {
        didSet { settle() }
    }
    /// How the run's pieces move as it takes its new shape.
    @ObservationIgnored var animation: Animation?

    // MARK: - Actions - Reading

    /// Whether `piece` is out of the run now: each button it is.
    func leavesOut(_ piece: LayoutPiece) -> Bool {
        piece.hides && piece.buttons.allSatisfy { ids.contains($0.id) }
    }

    /// The buttons of `piece` that are out of the run now. One no longer set
    /// to hide is never out, even while the run still names it.
    func hidden(in piece: LayoutPiece) -> [UUID] {
        piece.hidingButtons.map(\.id).filter(ids.contains)
    }

    // MARK: - Actions - Hiding

    /// Leaves `ids` out: at once as the run first shows, and from then on
    /// once nobody uses it.
    func leaveOut(_ ids: Set<UUID>) {
        let isFirst = wanted == nil
        wanted = ids
        if isFirst {
            if self.ids != ids { self.ids = ids }
        } else {
            settle()
        }
    }

    /// Takes the shape the run waits for where nobody uses it.
    func settle() {
        guard let wanted, wanted != ids, !holdsFocus, attention?.isInUse != true else { return }
        withAnimation(animation) { ids = wanted }
    }
}

extension EnvironmentValues {
    /// The buttons the run a piece stands in leaves out.
    @Entry var browserLayoutHiddenButtons: BrowserLayoutHiddenButtons? = nil
}
