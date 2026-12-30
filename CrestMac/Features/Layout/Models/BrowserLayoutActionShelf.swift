import SwiftUI

/// Which of the actions a layout may hold the editor's tray lists: all of
/// them, those the layout already holds, or one section's.
struct BrowserLayoutActionShelf: Hashable {
    // MARK: - Static Variables

    static let all = BrowserLayoutActionShelf(section: nil, listsOnlyPlaced: false)
    static let placed = BrowserLayoutActionShelf(section: nil, listsOnlyPlaced: true)

    // MARK: - Variables

    /// The one section the shelf lists, or nil for every one.
    private let section: CommandSection?
    /// Whether the shelf leaves out the actions the layout doesn't hold.
    private let listsOnlyPlaced: Bool

    var title: LocalizedStringResource {
        section?.title ?? (listsOnlyPlaced ? "In This Layout" : "All Actions")
    }

    var symbol: String {
        section?.symbol ?? (listsOnlyPlaced ? "checkmark.circle" : "square.grid.2x2")
    }

    // MARK: - Initializers

    private init(section: CommandSection?, listsOnlyPlaced: Bool) {
        self.section = section
        self.listsOnlyPlaced = listsOnlyPlaced
    }

    /// The shelf of the actions in `section`.
    static func section(_ section: CommandSection) -> BrowserLayoutActionShelf {
        BrowserLayoutActionShelf(section: section, listsOnlyPlaced: false)
    }

    // MARK: - Actions - Listing

    /// Of `sections`, those with an action the shelf lists, with only those
    /// actions.
    func lists(_ sections: [LayoutActionSection]) -> [LayoutActionSection] {
        sections.compactMap { offered in
            guard section == nil || offered.section == section else { return nil }
            guard listsOnlyPlaced else { return offered }
            let actions = offered.actions.filter { $0.placedID != nil }
            return actions.isEmpty ? nil : LayoutActionSection(section: offered.section, actions: actions)
        }
    }
}
