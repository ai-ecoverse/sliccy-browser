import Combine
import SwiftUI

extension EnvironmentValues {
    /// Where the window's stage has the page and the top bar's own pieces
    /// from the bars' leading end, or nil outside the stage.
    @Entry var browserShellStageBarRoom: BrowserShellStageBarRoom? = nil
}

/// How far in from the bars' leading end the page stands, frame by frame,
/// as the shell's stage moves it, and where the top bar's own pieces start:
/// the room a bar running only over the page leaves free over the side
/// there.
///
/// The bars hear of each change rather than observe it. The stage changes
/// it inside SwiftUI's update of its own view, and a read of an observed
/// value that a change sets off in that update would make the stage's view
/// depend on it, to be updated again on every change.
@MainActor
final class BrowserShellStageBarRoom {
    // MARK: - Variables

    /// From the bars' leading end to the page's.
    private(set) var page: CGFloat = 0
    /// From the bars' leading end to the top bar's own pieces, past the
    /// pieces the window's corner holds while the sidebar is hidden, and
    /// with the page as it shows.
    private(set) var top: CGFloat = 0
    /// Sends as either changes.
    let changes = PassthroughSubject<Void, Never>()

    // MARK: - Mutators

    func set(page: CGFloat, top: CGFloat) {
        guard page != self.page || top != self.top else { return }
        self.page = page
        self.top = top
        changes.send()
    }
}
