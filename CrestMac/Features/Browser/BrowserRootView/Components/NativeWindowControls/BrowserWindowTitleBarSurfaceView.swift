import AppKit

/// Empty window chrome that acts as the window's title bar. Like AppKit's own
/// title bar, it answers each mouse-down by its click count: a press starts a
/// window drag, and the second press of a double-click performs the person's
/// title-bar action instead.
///
/// Under the title bar of a movable window, AppKit's own title bar takes a
/// double-click before it reaches the surface, and the window server may
/// already be dragging the window from a press. Starting the drag here too keeps
/// the surface moving the window where AppKit does not: below the title bar,
/// and under it while a page holds the window still
/// (`BrowserWindowTitleBarGuard`).
///
/// Its menu opens the layout editor, where the chrome is a layout's.
@MainActor
final class BrowserWindowTitleBarSurfaceView: NSView {
    // MARK: - Variables

    /// The window's commands, which customize its layout; nil where the
    /// chrome is no layout's, and has no menu.
    var layoutCommands: BrowserWindowCommands?

    // MARK: - Actions - Mouse

    /// A press on an inactive window moves it at once, as its title bar does.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), let menu = menu(for: event) {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        // A window in fullscreen has no title bar to stand in for; its own
        // appears in the menu bar's place and moves it.
        guard let window, !window.styleMask.contains(.fullScreen) else { return }
        if event.clickCount == 2 {
            BrowserWindowTitleBarAction.current().perform(on: window)
        } else {
            window.performDrag(with: event)
        }
    }

    // MARK: - Actions - Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let layoutCommands else { return nil }
        let command = BrowserCommand.customizeLayout
        let item = NSMenuItem(
            title: String(localized: command.menuTitle ?? command.title), action: #selector(customizeLayout),
            keyEquivalent: "")
        item.show(symbol: command.symbol)
        item.target = self
        item.isEnabled = layoutCommands.actions.canPerform(command)
        item.setKeys(layoutCommands.menuKeys(of: command))
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item)
        return menu
    }

    @objc private func customizeLayout() {
        layoutCommands?.actions.perform(.customizeLayout)
    }
}
