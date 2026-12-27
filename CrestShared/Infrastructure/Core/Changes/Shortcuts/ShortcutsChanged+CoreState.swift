import Foundation

extension ShortcutsChanged {
    /// The core publishes every binding at once.
    @MainActor func apply(to state: CoreState) {
        state.shortcutBindings = bindings
        state.shortcuts = Dictionary(bindings.map { ($0.command, $0) }, uniquingKeysWith: { first, _ in first })
        state.numberedShortcuts = numbered
        state.fixedShortcuts = fixed
        state.shortcutsAreCustomized = isCustomized
    }
}
