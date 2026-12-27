import SwiftUI

/// The state a saved folder group keeps between events, and the moves its
/// parts may make, handed down together so a component reads only what it
/// needs to draw.
struct BrowserFolderGroupInteractionContext {
    let isExpanded: Binding<Bool>
    let editingFolderRequest: Binding<BrowserFolderRuntimeAssignment?>
    let draftTitle: Binding<String>
    let isChoosingColor: Binding<Bool>
    let isChoosingIcon: Binding<Bool>
    let folderSymbol: Binding<String>
    let isConfirmingDeletion: Binding<Bool>
    let collapsedTabVisibility: Binding<BrowserCollapsedFolderTabVisibilityState>
    let folderColor: Binding<BrandColor>
    /// Opens the folder on one just made inside it and starts naming that one.
    let nameNestedFolder: (UUID) -> Void
    let beginRenaming: () -> Void
    let toggleExpansion: () -> Void
    let closeAllTabs: () -> Void
    let beginTitleEditingIfNeeded: () -> Void
    let commitTitle: () -> Void
    let cancelTitleEditing: () -> Void
    let deleteFolder: () -> Void
}
