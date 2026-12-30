import SwiftUI

/// Draws a menu icon the core names, one view per kind.
@MainActor
protocol MenuIconDrawing {
    associatedtype FolderMenuIconView: View
    associatedtype SpaceCrestMenuIconView: View
    associatedtype SymbolMenuIconView: View
    associatedtype TintedSymbolMenuIconView: View

    func folderMenuIcon(_ value: FolderMenuIcon) -> FolderMenuIconView
    func spaceCrestMenuIcon(_ value: SpaceCrestMenuIcon) -> SpaceCrestMenuIconView
    func symbolMenuIcon(_ value: SymbolMenuIcon) -> SymbolMenuIconView
    func tintedSymbolMenuIcon(_ value: TintedSymbolMenuIcon) -> TintedSymbolMenuIconView
}

extension MenuIcon {
    @MainActor @ViewBuilder func drawn<Drawer: MenuIconDrawing>(by drawer: Drawer) -> some View {
        switch self {
        case .folderMenuIcon(let value): drawer.folderMenuIcon(value)
        case .spaceCrestMenuIcon(let value): drawer.spaceCrestMenuIcon(value)
        case .symbolMenuIcon(let value): drawer.symbolMenuIcon(value)
        case .tintedSymbolMenuIcon(let value): drawer.tintedSymbolMenuIcon(value)
        }
    }
}
