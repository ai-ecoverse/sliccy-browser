import SwiftUI

/// Opens a tab group from its card, over the list the card stands in. The
/// shell that draws the cards supplies it.
struct BrowserOpenFolderAction: Equatable {
    // MARK: - Variables

    /// Who opens the group, which tells one action from another.
    private let owner: ObjectIdentifier
    private let open: @MainActor (BrowserFolderCardOrigin) -> Void

    // MARK: - Initializers

    init(owner: AnyObject, open: @escaping @MainActor (BrowserFolderCardOrigin) -> Void) {
        self.owner = ObjectIdentifier(owner)
        self.open = open
    }

    // MARK: - Actions - Opening

    /// Opens the group whose card is `origin`.
    @MainActor
    func callAsFunction(_ origin: BrowserFolderCardOrigin) {
        open(origin)
    }

    // MARK: - Actions - Equality

    static func == (lhs: BrowserOpenFolderAction, rhs: BrowserOpenFolderAction) -> Bool {
        lhs.owner == rhs.owner
    }
}

extension EnvironmentValues {
    /// Opens a tab group from its card, or nil where nothing can.
    @Entry var openFolder: BrowserOpenFolderAction?
}
