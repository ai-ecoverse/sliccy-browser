import SwiftUI

/// The springs the shell's stage moves the sidebar and the page on, at the
/// slide length the person chose: the same curves the sidebar's SwiftUI
/// motions take, so a move keeps its feel wherever it is drawn. Crossing the
/// window keeps its own length, as the other changes of side the window
/// animates do.
struct BrowserShellStageMotion: Equatable {
    // MARK: - Variables

    /// Docking, and hiding a docked sidebar.
    let docking: Spring
    /// A put-away sidebar coming out over the page, or going back.
    let floating: Spring
    /// The sidebar crossing the window to its other side.
    let crossing: Spring

    // MARK: - Initializers

    /// Nil where the sidebar goes into place at once.
    init?(slide: BrowserSidebarSlide, reduceMotion: Bool) {
        guard !slide.snaps, !reduceMotion else { return nil }
        func spring(_ length: TimeInterval) -> Spring {
            // `CrestMotion`'s sidebar motions are `.smooth(duration:)`,
            // which is this spring.
            Spring(duration: length * slide.scale, bounce: 0)
        }
        docking = spring(CrestMotion.sidebarMorphTransition)
        floating = spring(CrestMotion.floatingPaneTransition)
        crossing = CrestMotion.collectionSpring
    }

    // MARK: - Actions - Choosing

    /// The spring for a move from `old` to `new`.
    func spring(from old: BrowserShellStagePlacement, to new: BrowserShellStagePlacement) -> Spring {
        if old.edge != new.edge { return crossing }
        guard old.presentation != new.presentation else { return docking }
        let docks = old.presentation == .docked || new.presentation == .docked
        return docks ? docking : floating
    }
}
