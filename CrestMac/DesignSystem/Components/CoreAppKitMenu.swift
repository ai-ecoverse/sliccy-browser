import AppKit

/// An AppKit menu of rows the core answered, for a view that opens its menu
/// itself. It is made as it opens and hands the chosen row to `choose`.
@MainActor
struct CoreAppKitMenu {
    // MARK: - Variables

    let rows: [MenuRow]
    /// The keys an item shows, where they aren't the row's own.
    var keys: ((MenuActionRow) -> BrowserShortcut?)?
    let choose: (MenuChoice) -> Void

    // MARK: - Actions - Making

    func make() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for row in rows { menu.addItem(item(for: row)) }
        return menu
    }

    private func item(for row: MenuRow) -> NSMenuItem {
        switch row {
        case .menuActionRow(let value): action(value)
        case .menuNoteRow(let value): note(value)
        case .menuSectionHeaderRow(let value): .sectionHeader(title: value.title)
        case .menuSeparatorRow: .separator()
        case .menuSubmenuRow(let value): submenu(value)
        case .menuToggleRow(let value): toggle(value)
        }
    }

    private func action(_ row: MenuActionRow) -> NSMenuItem {
        let item = CoreAppKitMenuItem(title: row.title) { choose(row.choice) }
        item.isEnabled = row.isEnabled
        item.toolTip = row.hint
        item.setKeys(keys.map { $0(row) } ?? row.keys.flatMap(BrowserShortcut.init(boundKeys:)))
        item.show(symbol: row.icon.symbol)
        return item
    }

    private func note(_ row: MenuNoteRow) -> NSMenuItem {
        let item = NSMenuItem(title: row.title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.show(symbol: row.icon.symbol)
        return item
    }

    private func submenu(_ row: MenuSubmenuRow) -> NSMenuItem {
        let item = NSMenuItem(title: row.title, action: nil, keyEquivalent: "")
        item.isEnabled = row.isEnabled
        item.show(symbol: row.icon.symbol)
        item.submenu = CoreAppKitMenu(rows: row.items, keys: keys, choose: choose).make()
        return item
    }

    private func toggle(_ row: MenuToggleRow) -> NSMenuItem {
        let item = CoreAppKitMenuItem(title: row.title) { choose(row.choice) }
        item.isEnabled = row.isEnabled
        item.state = row.isChecked ? .on : .off
        item.setKeys(row.keys.flatMap(BrowserShortcut.init(boundKeys:)))
        item.show(symbol: row.icon.symbol)
        return item
    }
}

/// A menu item that runs a closure.
@MainActor
private final class CoreAppKitMenuItem: NSMenuItem {
    // MARK: - Variables

    private let handler: @MainActor () -> Void

    // MARK: - Initializers

    init(title: String, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(choose), keyEquivalent: "")
        target = self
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

extension MenuIcon {
    /// The SF Symbol an AppKit menu shows for the icon.
    fileprivate var symbol: String {
        switch self {
        case .folderMenuIcon(let value): value.symbol
        case .spaceCrestMenuIcon(let value): value.symbol
        case .symbolMenuIcon(let value): value.symbol
        case .tintedSymbolMenuIcon(let value): value.symbol
        }
    }
}
