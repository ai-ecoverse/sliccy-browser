import AppKit

/// The layout counts its sides from the window's leading edge, while a person
/// knows them as left and right, which are what the core names them.
extension LayoutEdge {
    /// The edge as a person sees it, whose name and symbol it goes by: a side
    /// is the one across the window where the window reads right to left.
    @MainActor var seen: LayoutEdge {
        NSApp.userInterfaceLayoutDirection == .rightToLeft ? BrowserLayoutEdit.mirrored(self) : self
    }
}

extension LayoutCorner {
    /// The corner as a person sees it, whose name and symbol it goes by.
    @MainActor var seen: LayoutCorner {
        NSApp.userInterfaceLayoutDirection == .rightToLeft ? BrowserLayoutEdit.mirrored(self) : self
    }
}
