import AppKit

/// The rows the core answered for a page, in the context menu the page's engine
/// built: link and selection rows ahead of the engine's, led by the engine's
/// own row that opens the link in a new tab, and rows for the page after them,
/// with a separator between the groups. A row runs only while the page's view
/// is still in the window the menu opened in.
@MainActor
struct BrowserPageContextMenu {
    // MARK: - Types

    /// The engine's own row that opens the menu's link in a new tab, which
    /// Crest's item stands in for. It tells the core which link the person
    /// picked, so the tab goes where they open links, before the engine runs
    /// its row, which keeps the link's referrer and opener.
    @MainActor
    private final class NewTabRow: NSObject {
        let link: URL
        let engineItem: NSMenuItem
        weak var page: BrowserPage?

        init(opening link: URL, with engineItem: NSMenuItem, page: BrowserPage) {
            self.link = link
            self.engineItem = engineItem
            self.page = page
        }

        /// The item the menu shows in place of the engine's.
        func item() -> NSMenuItem {
            let item = NSMenuItem(
                title: engineItem.title, action: #selector(run(_:)), keyEquivalent: engineItem.keyEquivalent)
            item.keyEquivalentModifierMask = engineItem.keyEquivalentModifierMask
            item.identifier = engineItem.identifier
            item.show(engineItem.image)
            item.isEnabled = engineItem.isEnabled
            item.target = self
            // The menu item keeps its row alive.
            item.representedObject = self
            return item
        }

        @objc(runNewTabRow:) func run(_ sender: NSMenuItem) {
            guard let action = engineItem.action else { return }
            page?.corePage.pickMenuLink(link)
            NSApp.sendAction(action, to: engineItem.target, from: engineItem)
        }
    }

    // MARK: - Variables

    let answer: PageContentMenuAnswer
    let page: BrowserPage
    /// The page's view, whose window the menu opened in.
    let view: NSView

    // MARK: - Actions - Menu

    /// Puts the core's rows around what `menu` holds. `newTab` is the engine's
    /// own row that opens the link in a new tab, which leads the menu wherever
    /// the engine put it, and `link` the link it opens, when the page reported
    /// it.
    func insert(into menu: NSMenu, leading newTab: NSMenuItem? = nil, opening link: URL? = nil) {
        var leading = items(for: answer.leading)
        if answer.leadsWithNewTab, let newTab, menu.index(of: newTab) >= 0 {
            menu.removeItem(newTab)
            // An engine's row may come without an icon of its own.
            if newTab.image == nil { newTab.show(symbol: "plus.square.on.square") }
            leading.insert(link.map { NewTabRow(opening: $0, with: newTab, page: page).item() } ?? newTab, at: 0)
        }
        for (index, item) in leading.enumerated() { menu.insertItem(item, at: index) }
        if !leading.isEmpty, menu.items.count > leading.count { menu.insertItem(.separator(), at: leading.count) }
        let trailing = items(for: answer.trailing)
        if !trailing.isEmpty { menu.addItem(.separator()) }
        for item in trailing { menu.addItem(item) }
        removeStraySeparators(from: menu)
    }

    private func items(for rows: [MenuRow]) -> [NSMenuItem] {
        let browser = page.host?.browser
        return CoreAppKitMenu(
            rows: rows, space: { $0.destinationSpaceID.flatMap { browser?.spaceModel($0)?.identity } },
            choose: chooser()
        ).items()
    }

    /// Hands a row to the core on the main queue's next turn, once the engine's
    /// menu and the engine code that showed it have returned, while the page's
    /// view is still in the window the menu opened in.
    private func chooser() -> (MenuChoice) -> Void {
        let windowNumber = view.window?.windowNumber
        return { [weak page, weak view] choice in
            Task { @MainActor in
                guard let view, view.window?.windowNumber == windowNumber else { return }
                page?.choose(choice)
            }
        }
    }

    /// Drops the separators that no longer stand between two groups, as one
    /// left where a row moved out of a group of its own.
    private func removeStraySeparators(from menu: NSMenu) {
        var previousIsSeparator = true
        for item in menu.items {
            if item.isSeparatorItem, previousIsSeparator {
                menu.removeItem(item)
                continue
            }
            previousIsSeparator = item.isSeparatorItem
        }
        if let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    }
}
