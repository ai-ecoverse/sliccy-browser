import UIKit
import XCTest

@testable import CrestMobile

/// UIKit throws while the app launches when two items of one menu group have
/// the same keys, and leaves out a whole group whose item clashes with a
/// system item.
@MainActor
final class MobileBrowserMenuBarTests: XCTestCase {
    func testEveryGroupStandsInTheMenuBarAndClashingKeysAreGivenUp() throws {
        // UIKit builds the menu when something first asks for it, as the menu
        // bar does at launch on a Mac.
        let root = UIMainMenuSystem.shared.perform(NSSelectorFromString("_rootMenu"))?.takeUnretainedValue()
        let inputs = Self.keyCommands(in: try XCTUnwrap(root as? UIMenu))
            .filter { $0.modifierFlags == .command && $0.action == Self.commandAction }
            .compactMap(\.input)
        // One item of each group.
        for input in ["n", "w", "l", "d", "f", "p", "s"] {
            XCTAssertEqual(inputs.filter { $0 == input }.count, 1, "⌘\(input)")
        }

        let shortcuts = BrowserShortcutStore()
        let commands = MobileBrowserCommands(shortcuts: shortcuts)
        let undo = BrowserShortcut(key: .character("z"), modifiers: .command)
        XCTAssertNil(commands.keys(undo, for: .showHistory))
        let newTab = try XCTUnwrap(shortcuts.shortcut(for: .newTab))
        XCTAssertNil(commands.keys(newTab, for: .showHistory))
        XCTAssertEqual(commands.keys(newTab, for: .newTab), newTab.keyboardShortcut)
    }

    /// The action SwiftUI gives every item of the app's own commands.
    private static let commandAction = NSSelectorFromString("_performMainMenuShortcutKeyCommand:")

    private static func keyCommands(in element: UIMenuElement) -> [UIKeyCommand] {
        if let menu = element as? UIMenu { return menu.children.flatMap { keyCommands(in: $0) } }
        return (element as? UIKeyCommand).map { [$0] } ?? []
    }
}
