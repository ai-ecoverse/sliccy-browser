import Foundation

/// What opened the palette: a new tab, or editing the address of the tab a
/// window shows, which starts the query at that address.
enum BrowserCommandPaletteMode: Equatable, Hashable, Sendable {
    case newTab
    case editLocation(String)

    // MARK: - Variables

    var surface: PaletteSurface {
        switch self {
        case .newTab: .newTab
        case .editLocation: .location
        }
    }

    var initialQuery: String {
        switch self {
        case .newTab: ""
        case .editLocation(let address): address
        }
    }

    /// Whether a palette opened this way stands at the window's address field,
    /// where one is in reach: always to edit the address, and for a new tab
    /// where the person chose so.
    func opensAtField(forNewTab newTabOpensAtField: Bool) -> Bool {
        !surface.startsNewTab || newTabOpensAtField
    }

    /// The query a palette opened this way over a page at `address` starts
    /// with, whatever address the mode carries.
    func initialQuery(over address: String) -> String {
        switch self {
        case .newTab: ""
        case .editLocation: address
        }
    }
}
