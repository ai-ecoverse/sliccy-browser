import SwiftUI

/// Runs the core's commands in the window a view is in, on every shell, for
/// views the shells share, such as a menu the core lays out.
@MainActor
protocol BrowserCommandRunner {
    /// Where the commands run now, as the core reads it.
    var context: CommandContext { get }

    /// Runs `command` on the Space `spaceID`, which the window may not show.
    func perform(_ command: BrowserCommand, inSpace spaceID: UUID)
}

extension EnvironmentValues {
    /// Runs the commands of the window a view is in; nil outside a window that
    /// runs them.
    @Entry var browserCommandRunner: (any BrowserCommandRunner)? = nil
}
