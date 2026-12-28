import AppKit

/// What else a person can do with a row's keys. It is made as it opens, so a
/// page of rows brings no menus of its own.
@MainActor
struct BrowserShortcutRowMenu {
    // MARK: - Variables

    let row: BrowserShortcutRow
    let model: BrowserShortcutSettingsModel

    // MARK: - Actions - Presentation

    /// Opens the menu where the pointer pressed.
    func present() {
        guard let window = NSApp.keyWindow, let view = window.contentView, let menu = menu() else { return }
        let location =
            NSApp.currentEvent.map { view.convert($0.locationInWindow, from: nil) }
            ?? NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        menu.popUp(positioning: nil, at: location, in: view)
    }

    private func menu() -> NSMenu? {
        guard let options = model.options(for: row) else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if !options.numbers.isEmpty { menu.addItem(numbers(options.numbers)) }
        menu.addItem(
            BrowserShortcutMenuItem(
                MenuLabel.clearShortcut.text, symbol: "delete.left",
                isEnabled: !row.caps.isEmpty || row.differs
            ) { model.clear(row) })
        menu.addItem(
            BrowserShortcutMenuItem(
                MenuLabel.resetToDefault.text, symbol: "arrow.counterclockwise",
                isEnabled: row.isCustomized
            ) { model.reset(row) })
        menu.addItem(.separator())
        menu.addItem(
            BrowserShortcutMenuItem(
                MenuLabel.repeatWhileHeld.text, symbol: "repeat", isOn: options.repeatsWhileHeld
            ) {
                model.choose(repeatsWhileHeld: !options.repeatsWhileHeld, for: row)
            })
        guard options.choosesPreference else { return menu }
        menu.addItem(.separator())
        menu.addItem(
            .sectionHeader(title: String(localized: MenuLabel.whenWebsiteUsesTheseKeys.text)))
        for preference in ShortcutPreference.all {
            menu.addItem(
                BrowserShortcutMenuItem(
                    preference.title, symbol: preference.symbol, isOn: preference == options.preference
                ) { model.choose(preference, for: row) })
        }
        return menu
    }

    /// Each number of the row with its own keys, which picking it changes.
    private func numbers(_ bindings: [ShortcutBinding]) -> NSMenuItem {
        let item = NSMenuItem(
            title: String(localized: MenuLabel.changeOneNumber.text), action: nil, keyEquivalent: "")
        item.show(symbol: "number")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for binding in bindings {
            let number = BrowserShortcutMenuItem(binding.command.title, symbol: binding.command.symbol) {
                model.beginRecording(binding.command, in: row.id)
            }
            number.subtitle =
                binding.caps.isEmpty
                ? String(localized: SettingsLabel.noKeys.text) : binding.caps.displayString()
            submenu.addItem(number)
        }
        item.submenu = submenu
        return item
    }
}

/// A menu item that runs a closure.
@MainActor
private final class BrowserShortcutMenuItem: NSMenuItem {
    // MARK: - Variables

    private let handler: @MainActor () -> Void

    // MARK: - Initializers

    init(
        _ title: LocalizedStringResource, symbol: String, isEnabled: Bool = true, isOn: Bool = false,
        handler: @escaping @MainActor () -> Void
    ) {
        self.handler = handler
        super.init(title: String(localized: title), action: #selector(choose), keyEquivalent: "")
        target = self
        self.isEnabled = isEnabled
        state = isOn ? .on : .off
        show(symbol: symbol)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Choosing

    @objc private func choose() {
        handler()
    }
}
