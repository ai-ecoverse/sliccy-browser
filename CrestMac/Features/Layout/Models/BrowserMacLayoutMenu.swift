import AppKit

/// View › Layout: the core's layout presets, each of which lays the window's
/// chrome out at once, the layout editor, and the default layout. The presets
/// and the default go to the core, which keeps the one layout every window
/// wears; the editor opens over the browser window the person is using. The
/// preset the layout matches is checked.
@MainActor
final class BrowserMacLayoutMenu: NSObject, NSMenuItemValidation, NSMenuDelegate {
    // MARK: - Variables

    private unowned let shell: BrowserMacShell

    // MARK: - Initializers

    init(shell: BrowserMacShell) {
        self.shell = shell
    }

    // MARK: - Actions - Installation

    /// Adds the Layout submenu to `menu`, after `customize`, the editor's
    /// command item, which the menu bar keeps with its other commands.
    func install(in menu: NSMenu, customize: NSMenuItem?) {
        let item = NSMenuItem(title: String(localized: "Layout"), action: nil, keyEquivalent: "")
        item.show(symbol: "rectangle.3.group")
        let layout = NSMenu(title: item.title)
        layout.delegate = self
        if let customize {
            customize.menu?.removeItem(customize)
            layout.addItem(customize)
            layout.addItem(.separator())
        }
        for preset in LayoutPreset.all {
            let row = NSMenuItem(
                title: String(localized: preset.title), action: #selector(applyPreset(_:)), keyEquivalent: "")
            row.show(symbol: preset.symbol)
            row.representedObject = preset
            row.target = self
            layout.addItem(row)
        }
        layout.addItem(.separator())
        let reset = NSMenuItem(
            title: String(localized: "Reset Layout…"), action: #selector(resetLayout(_:)), keyEquivalent: "")
        reset.show(symbol: "arrow.counterclockwise")
        reset.target = self
        layout.addItem(reset)
        item.submenu = layout
        menu.addItem(item)
    }

    /// Checks the preset the core says the layout matches.
    func menuWillOpen(_ menu: NSMenu) {
        guard let core = shell.application?.browser.core else { return }
        let offers = try? core.query(OfferLayoutPresets())
        let current = offers?.presets.first(where: \.isCurrent)?.preset
        for item in menu.items {
            guard let preset = item.representedObject as? LayoutPreset else { continue }
            item.state = preset == current ? .on : .off
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let state = shell.application?.browser.core.state, let layout = state.deviceLayout else { return false }
        let takesChanges = BrowserLayoutEditorSession.takesChanges(layout)
        if item.action == #selector(resetLayout(_:)) { return state.deviceLayoutHistory.canReset && takesChanges }
        return takesChanges
    }

    // MARK: - Mutators

    @objc private func applyPreset(_ item: NSMenuItem) {
        guard let preset = item.representedObject as? LayoutPreset,
            let core = shell.application?.browser.core, let layout = core.state.deviceLayout
        else { return }
        _ = try? core.send(ApplyLayoutPreset(preset: preset, expectedRevision: layout.revision))
    }

    /// Asks first, over the window in front, then puts the default layout
    /// back.
    @objc private func resetLayout(_ item: NSMenuItem) {
        guard let core = shell.application?.browser.core, core.state.deviceLayout != nil else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Reset the layout?")
        alert.informativeText = String(localized: "Every window goes back to the default layout.")
        alert.addButton(withTitle: String(localized: "Reset Layout"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        let reset = { [weak self] (response: NSApplication.ModalResponse) in
            guard response == .alertFirstButtonReturn, let core = self?.shell.application?.browser.core,
                let layout = core.state.deviceLayout
            else { return }
            _ = try? core.send(ResetDeviceLayout(expectedRevision: layout.revision))
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: reset)
        } else {
            reset(alert.runModal())
        }
    }
}
