import AppKit

extension NSMenuItem {
    // MARK: - Actions - Drawing

    /// Shows `image` beside the title. From macOS 27 AppKit hides a menu's
    /// images unless the item asks for its own, and every row of Crest's has
    /// one.
    func show(_ image: NSImage?) {
        self.image = image
        if #available(macOS 27.0, *) { preferredImageVisibility = image == nil ? .automatic : .visible }
    }

    /// Shows the SF Symbol `symbol` beside the title.
    func show(symbol: String) {
        show(NSImage(systemSymbolName: symbol, accessibilityDescription: nil))
    }
}
