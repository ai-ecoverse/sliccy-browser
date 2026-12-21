import Foundation

/// Native presentation routes supplied by the sidebar's platform shell.
/// Optional routes are omitted when that shell reaches the feature elsewhere.
@MainActor
struct BrowserSidebarChromeActions {
    /// Opens the Space's own settings, wherever this shell keeps them.
    let presentSpaceSettings: (BrowserSpaceRuntimeAssignment) -> Void

    /// Brings the Space's history on screen, inline or as a sheet.
    let presentHistory: (BrowserSpaceRuntimeAssignment) -> Void

    /// Opens the saved-password list. Absent where the sidebar has no route to
    /// it and the reader reaches passwords through settings instead.
    let presentPasswords: (() -> Void)?

    /// Adds a Space and opens it for editing. Absent where the sidebar offers
    /// no create affordance of its own.
    let createSpace: (() -> Void)?

    init(
        presentSpaceSettings: @escaping (BrowserSpaceRuntimeAssignment) -> Void,
        presentHistory: @escaping (BrowserSpaceRuntimeAssignment) -> Void,
        presentPasswords: (() -> Void)? = nil,
        createSpace: (() -> Void)? = nil
    ) {
        self.presentSpaceSettings = presentSpaceSettings
        self.presentHistory = presentHistory
        self.presentPasswords = presentPasswords
        self.createSpace = createSpace
    }
}
