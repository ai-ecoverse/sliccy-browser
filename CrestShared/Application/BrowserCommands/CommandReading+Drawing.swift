import Foundation

/// What the menus, buttons and keys of an Apple app read from a command.
extension CommandReading {
    /// Whether the command runs now.
    var canPerform: Bool { obstacle == nil }

    /// Whether its keys do anything: it runs, or the refusal says why not.
    var answersKeys: Bool { canPerform || tellsObstacle }

    /// Whether what the command shows is showing, which a menu checks and a
    /// button marks. One whose title says it, such as Hide Sidebar, isn't
    /// marked as well.
    var isMarked: Bool { isOn == true && title == nil }

    /// What the menus call the command now: as it follows what the window
    /// shows, or else as the command names itself there.
    var menuTitle: String {
        title ?? String(localized: call.command.menuTitle ?? call.command.title)
    }
}
