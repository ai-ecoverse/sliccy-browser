import SwiftUI

/// Gives a window's controls the keys the menu bar binds, which they show
/// only while a hardware keyboard is attached, for the way the window reads.
struct MobileCommandKeys: ViewModifier {
    let shortcuts: BrowserShortcutStore

    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .environment(\.browserShortcuts, shortcuts)
            .environment(\.commandKeysActHere, MobileHardwareKeyboard.shared.isAttached)
            .onChange(of: layoutDirection, initial: true) { _, direction in
                shortcuts.report(direction == .rightToLeft ? .rightToLeft : .leftToRight)
            }
    }
}
