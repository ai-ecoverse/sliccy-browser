import AppKit

/// What else a person can do with a row's keys, as the core lays it out. It is
/// made as it opens, so a page of rows brings no menus of its own.
@MainActor
struct BrowserShortcutRowMenu {
    // MARK: - Variables

    let row: BrowserShortcutRow
    let model: BrowserShortcutSettingsModel

    // MARK: - Actions - Presentation

    /// Opens the menu where the pointer pressed.
    func present() {
        let rows = model.menuRows(for: row)
        guard !rows.isEmpty, let window = NSApp.keyWindow, let view = window.contentView else { return }
        let menu = CoreAppKitMenu(rows: rows) { model.choose($0, in: row) }.make()
        let location =
            NSApp.currentEvent.map { view.convert($0.locationInWindow, from: nil) }
            ?? NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        menu.popUp(positioning: nil, at: location, in: view)
    }
}
