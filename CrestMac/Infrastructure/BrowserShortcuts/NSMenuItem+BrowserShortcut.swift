import AppKit

extension NSMenuItem {
    /// Gives the item the keys of `shortcut`, as Crest runs them and Settings
    /// shows them. AppKit would otherwise turn arrows and brackets around in
    /// a right-to-left language.
    func setKeys(_ shortcut: BrowserShortcut?) {
        allowsAutomaticKeyEquivalentMirroring = false
        keyEquivalent = shortcut.map { String($0.key.keyEquivalent.character) } ?? ""
        keyEquivalentModifierMask = shortcut?.modifiers.appKitModifierFlags ?? []
    }
}
