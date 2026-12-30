import Foundation

/// Native presentation routes supplied by the sidebar's platform shell.
/// Optional routes are omitted when that shell reaches the feature elsewhere.
@MainActor
struct BrowserSidebarChromeActions {
    /// Opens the Space's own settings, wherever this shell keeps them.
    let presentSpaceSettings: (BrowserSpaceRuntimeAssignment) -> Void

    /// Brings the Space's history on screen, inline or as a sheet. Absent
    /// where the sidebar has no control of its own for it.
    let presentHistory: ((BrowserSpaceRuntimeAssignment) -> Void)?

    /// Opens the saved-password list. Absent where the sidebar has no route to
    /// it and the reader reaches passwords through settings instead.
    let presentPasswords: (() -> Void)?

    /// Opens the settings of a Space just made, its name ready to type. Absent
    /// where the sidebar makes none.
    let presentNewSpace: ((BrowserSpaceRuntimeAssignment) -> Void)?

    init(
        presentSpaceSettings: @escaping (BrowserSpaceRuntimeAssignment) -> Void,
        presentHistory: ((BrowserSpaceRuntimeAssignment) -> Void)? = nil,
        presentPasswords: (() -> Void)? = nil,
        presentNewSpace: ((BrowserSpaceRuntimeAssignment) -> Void)? = nil
    ) {
        self.presentSpaceSettings = presentSpaceSettings
        self.presentHistory = presentHistory
        self.presentPasswords = presentPasswords
        self.presentNewSpace = presentNewSpace
    }
}
