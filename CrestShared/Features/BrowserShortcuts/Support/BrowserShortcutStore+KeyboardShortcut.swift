import SwiftUI

extension BrowserShortcutStore {
    func keyboardShortcut(
        for command: BrowserCommand
    ) -> KeyboardShortcut? {
        shortcut(for: command).map(\.keyboardShortcut)
    }
}
