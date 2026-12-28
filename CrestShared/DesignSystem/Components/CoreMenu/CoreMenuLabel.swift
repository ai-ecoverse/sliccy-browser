import SwiftUI

/// The title and icon of a menu row the core answers, in the original colors
/// a native menu keeps only for a drawn image.
struct CoreMenuLabel: MenuIconDrawing {
    // MARK: - Variables

    let title: String
    /// The Space the row's crest stands for, whose own identity also draws its
    /// lock, or nil when the row names none.
    let space: BrowserSpaceIdentity?

    // MARK: - Actions - Drawing

    func folderMenuIcon(_ value: FolderMenuIcon) -> some View {
        Label {
            Text(verbatim: title)
        } icon: {
            BrowserFolderMenuIcon(folderSymbol: value.symbol, color: value.tint)
        }
    }

    func spaceCrestMenuIcon(_ value: SpaceCrestMenuIcon) -> some View {
        BrowserSpaceIdentityLabel(identity: space ?? BrowserSpaceIdentity(crest: value, name: title), title: title)
    }

    func symbolMenuIcon(_ value: SymbolMenuIcon) -> some View {
        Label {
            Text(verbatim: title)
        } icon: {
            Image(systemName: value.symbol)
        }
    }

    func tintedSymbolMenuIcon(_ value: TintedSymbolMenuIcon) -> some View {
        Label {
            Text(verbatim: title)
        } icon: {
            BrowserFolderMenuIcon(systemName: value.symbol, color: value.tint)
        }
    }
}
