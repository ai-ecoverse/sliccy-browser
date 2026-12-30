import UIKit

/// Finishes the menu bar SwiftUI makes from `MobileBrowserCommands`, where
/// SwiftUI has no way to. A menu item holds one chord, so each other chord of
/// a command, such as the arrows for Back, gets an item of its own that never
/// shows. The system's File items that repeat the core's go.
@MainActor
final class MobileApplicationDelegate: UIResponder, UIApplicationDelegate {
    // MARK: - Static Variables

    /// The system's Open and Close Window. UIKit has no name for the first. On a
    /// Mac, Close Tab already took the place of the second.
    private static let repeatedMenus: [UIMenu.Identifier] =
        [UIMenu.Identifier("com.apple.menu.open")] + (MobileMenuKeys.isOnMac ? [] : [.close])

    // MARK: - Variables

    private var shortcuts: BrowserShortcutStore?
    private var application: MobileApplicationActionPerformer?

    // MARK: - Actions - Following

    /// Gives the menu bar the other chords `shortcuts` holds, now and after
    /// each change, which run where `application` runs commands.
    func follow(_ shortcuts: BrowserShortcutStore, runningIn application: MobileApplicationActionPerformer) {
        self.shortcuts = shortcuts
        self.application = application
        withObservationTracking {
            _ = shortcuts.bindings
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow(shortcuts, runningIn: application) }
        }
        UIMenuSystem.main.setNeedsRebuild()
    }

    // MARK: - Actions - Menus

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        for menu in Self.repeatedMenus { builder.remove(menu: menu) }
        builder.insertChild(UIMenu(options: .displayInline, children: alternateItems), atEndOfMenu: .view)
    }

    /// A hidden item for each other chord of each command.
    private var alternateItems: [UIKeyCommand] {
        guard let shortcuts else { return [] }
        let menuKeys = MobileMenuKeys(shortcuts: shortcuts)
        return shortcuts.bindings.map(\.command).flatMap { command in
            menuKeys.alternates(for: command).compactMap { keys in
                UIKeyCommand(command, on: keys, action: #selector(runCommand(_:)))
            }
        }
    }

    /// Runs the item's command, or nothing where it can't run now. The item
    /// keeps the keys even then: WebKit in iOS 26 crashes on Command-Right
    /// when it reaches a page where nothing is being typed.
    @objc private func runCommand(_ item: UICommand) {
        guard let command = BrowserCommand.named(item.propertyList as? String) else { return }
        application?.commands.perform(command)
    }
}

extension UIKeyCommand {
    /// A hidden item that runs `command` on `keys`, or nil where UIKit has no
    /// name for the key. The core has already turned an arrow for a
    /// right-to-left interface.
    fileprivate convenience init?(_ command: BrowserCommand, on keys: BrowserShortcut, action: Selector) {
        guard let input = keys.key.keyCommandInput else { return nil }
        self.init(
            title: String(localized: command.title), action: action, input: input,
            modifierFlags: UIKeyModifierFlags(keys.modifiers.eventModifiers), propertyList: command.name,
            attributes: .hidden)
        allowsAutomaticMirroring = false
    }
}

extension BrowserShortcutKey {
    /// The key as UIKit names it, or nil where it has no name for it.
    fileprivate var keyCommandInput: String? {
        switch self {
        case .character(let character): String(character)
        case .special(let key): key.keyCommandInput
        }
    }
}

extension ShortcutSpecialKey {
    fileprivate var keyCommandInput: String? { Self.keyCommandInputs[self] }

    /// UIKit's own name for each special key that has one.
    private static let keyCommandInputs: [ShortcutSpecialKey: String] = [
        .tab: "\t", .leftArrow: UIKeyCommand.inputLeftArrow, .rightArrow: UIKeyCommand.inputRightArrow,
        .upArrow: UIKeyCommand.inputUpArrow, .downArrow: UIKeyCommand.inputDownArrow,
        .escape: UIKeyCommand.inputEscape, .returnKey: "\r", .delete: "\u{8}",
        .forwardDelete: UIKeyCommand.inputDelete, .home: UIKeyCommand.inputHome, .end: UIKeyCommand.inputEnd,
        .pageUp: UIKeyCommand.inputPageUp, .pageDown: UIKeyCommand.inputPageDown, .space: " ",
    ]
}
