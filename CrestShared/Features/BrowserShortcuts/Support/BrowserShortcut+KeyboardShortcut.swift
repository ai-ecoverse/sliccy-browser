import SwiftUI

extension BrowserShortcut {
    /// The keys as Crest runs them and Settings shows them. The core has
    /// already turned an arrow for a right-to-left interface, and SwiftUI would
    /// turn it back.
    var keyboardShortcut: KeyboardShortcut {
        KeyboardShortcut(
            key.keyEquivalent,
            modifiers: modifiers.eventModifiers,
            localization: .withoutMirroring
        )
    }
}
