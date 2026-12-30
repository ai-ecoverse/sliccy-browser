import Foundation

/// How a surface edits what its menu is for where it stands: a sidebar's row
/// in place, a strip's chip in a popover.
struct BrowserSidebarMenuEditing {
    // MARK: - Variables

    let rename: () -> Void
    let changeIcon: () -> Void
    /// Shows a saved or pinned tab's saved address, given here, for typing
    /// another; a folder or split has none.
    var editAddress: (String) -> Void = { _ in }
    /// Opens the picker of a folder's or split's color; a tab has none.
    var changeColor: () -> Void = {}
    /// Shows a folder just made inside this one and starts naming it.
    var nameNestedFolder: (UUID) -> Void = { _ in }
}
