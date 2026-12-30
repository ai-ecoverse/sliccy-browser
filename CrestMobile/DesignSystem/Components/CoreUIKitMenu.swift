import SwiftUI
import UIKit

/// UIKit menu elements for rows the core answered, for a menu the system
/// presents, such as a held link's. It hands the chosen row to `choose`.
@MainActor
struct CoreUIKitMenu {
    // MARK: - Types

    /// The rows between two separators, or under a heading.
    private struct Group {
        var title = ""
        var rows: [MenuRow] = []
    }

    // MARK: - Variables

    let rows: [MenuRow]
    /// The pixels in a point where the menu shows, for the crests drawn in it.
    let displayScale: CGFloat
    let choose: (MenuChoice) -> Void

    // MARK: - Actions - Making

    /// The rows in the core's order, each group of them set off from the next.
    func elements() -> [UIMenuElement] {
        let groups = groups
        guard groups.count > 1 || groups.first?.title.isEmpty == false else {
            return groups.flatMap { $0.rows.compactMap(element(for:)) }
        }
        return groups.map {
            UIMenu(title: $0.title, options: .displayInline, children: $0.rows.compactMap(element(for:)))
        }
    }

    private var groups: [Group] {
        var groups = [Group()]
        for row in rows {
            switch row {
            case .menuSectionHeaderRow(let header): groups.append(Group(title: header.title))
            case .menuSeparatorRow: groups.append(Group())
            default: groups[groups.count - 1].rows.append(row)
            }
        }
        return groups.filter { !$0.rows.isEmpty }
    }

    private func element(for row: MenuRow) -> UIMenuElement? {
        switch row {
        case .menuActionRow(let value):
            action(value.title, icon: value.icon, choice: value.choice, attributes: attributes(of: value))
        case .menuNoteRow(let value):
            UIAction(title: value.title, image: image(of: value.icon, titled: value.title), attributes: .disabled) {
                _ in
            }
        case .menuSectionHeaderRow, .menuSeparatorRow: nil
        case .menuSubmenuRow(let value):
            UIMenu(
                title: value.title, image: image(of: value.icon, titled: value.title),
                children: CoreUIKitMenu(rows: value.items, displayScale: displayScale, choose: choose).elements())
        case .menuToggleRow(let value):
            action(
                value.title, icon: value.icon, choice: value.choice, attributes: value.isEnabled ? [] : .disabled,
                state: value.isChecked ? .on : .off)
        }
    }

    private func attributes(of row: MenuActionRow) -> UIMenuElement.Attributes {
        var attributes: UIMenuElement.Attributes = []
        if !row.isEnabled { attributes.insert(.disabled) }
        if row.isDestructive { attributes.insert(.destructive) }
        return attributes
    }

    private func action(
        _ title: String, icon: MenuIcon, choice: MenuChoice, attributes: UIMenuElement.Attributes,
        state: UIMenuElement.State = .off
    ) -> UIAction {
        UIAction(title: title, image: image(of: icon, titled: title), attributes: attributes, state: state) { _ in
            choose(choice)
        }
    }

    // MARK: - Actions - Drawing

    /// A Space's crest in its own colors, or any other icon's symbol.
    private func image(of icon: MenuIcon, titled title: String) -> UIImage? {
        switch icon {
        case .folderMenuIcon(let value): return UIImage(systemName: value.symbol)
        case .spaceCrestMenuIcon(let value):
            let identity = BrowserSpaceIdentity(crest: value, name: title)
            let renderer = ImageRenderer(content: BrowserSpaceIdentityIcon(identity: identity))
            renderer.scale = displayScale
            return renderer.uiImage?.withRenderingMode(.alwaysOriginal)
        case .symbolMenuIcon(let value): return UIImage(systemName: value.symbol)
        case .tintedSymbolMenuIcon(let value): return UIImage(systemName: value.symbol)
        }
    }
}
