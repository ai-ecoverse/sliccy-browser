import UIKit
import XCTest

@testable import CrestMobile

/// UIKit throws while the app launches when two items of one menu group have
/// the same keys, and leaves out a whole group whose item clashes with a
/// system item.
@MainActor
final class MobileBrowserMenuBarTests: XCTestCase {
    /// The keys of one menu item, as UIKit holds them.
    private struct Keys: Hashable, CustomStringConvertible {
        let input: String
        var modifiers: UIKeyModifierFlags = .command

        var description: String { "\(input) with modifiers \(modifiers.rawValue)" }

        func hash(into hasher: inout Hasher) {
            hasher.combine(input)
            hasher.combine(modifiers.rawValue)
        }
    }

    func testEveryGroupStandsInTheMenuBarAndClashingKeysAreGivenUp() throws {
        // UIKit builds the menu when something first asks for it, as the menu
        // bar does at launch on a Mac.
        let root = UIMainMenuSystem.shared.perform(NSSelectorFromString("_rootMenu"))?.takeUnretainedValue()
        let items = Self.keyCommands(in: try XCTUnwrap(root as? UIMenu))
        let commands = items.filter { $0.action == Self.commandAction }.compactMap(Self.keys)
        // Items of each group: File with Close Tab and Print, View, Navigate,
        // Tabs, Spaces and Page.
        let groups = [
            Keys(input: "t"), Keys(input: "w"), Keys(input: "p"), Keys(input: "s"), Keys(input: "l"), Keys(input: "d"),
            Keys(input: UIKeyCommand.inputLeftArrow, modifiers: [.command, .alternate]), Keys(input: "f"),
        ]
        for keys in groups { XCTAssertEqual(commands.filter { $0 == keys }.count, 1, "\(keys)") }
        // An iPhone shows one window, so it offers no other.
        let opensWindows = UIDevice.current.userInterfaceIdiom != .phone
        XCTAssertEqual(commands.filter { $0 == Keys(input: "n") }.count, opensWindows ? 1 : 0, "New Window")
        // The system's items and the hidden ones for other keys count too.
        let repeated = Dictionary(grouping: items.compactMap(Self.keys)) { $0 }.filter { $0.value.count > 1 }.keys
        XCTAssertTrue(repeated.isEmpty, "Two items hold \(repeated.map(\.description))")

        let shortcuts = BrowserShortcutStore()
        let menuKeys = MobileMenuKeys(shortcuts: shortcuts)
        let undo = BrowserShortcut(key: .character("z"), modifiers: .command)
        XCTAssertNil(menuKeys.keys(undo, for: .showHistory))
        let newTab = try XCTUnwrap(shortcuts.shortcut(for: .newTab))
        XCTAssertNil(menuKeys.keys(newTab, for: .showHistory))
        XCTAssertEqual(menuKeys.keys(newTab, for: .newTab), newTab)
    }

    /// The action SwiftUI gives every item of the app's own commands.
    private static let commandAction = NSSelectorFromString("_performMainMenuShortcutKeyCommand:")

    private static func keys(of command: UIKeyCommand) -> Keys? {
        command.input.map { Keys(input: $0, modifiers: command.modifierFlags) }
    }

    private static func keyCommands(in element: UIMenuElement) -> [UIKeyCommand] {
        if let menu = element as? UIMenu { return menu.children.flatMap { keyCommands(in: $0) } }
        return (element as? UIKeyCommand).map { [$0] } ?? []
    }
}
