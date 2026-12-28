import SwiftUI

/// The buttons of the system's own column beside a wide window on iPhone Duo,
/// or of its top bar while the display is upright, each an item the system
/// draws.
struct MobileLayoutColumnItems: ToolbarContent {
    // MARK: - Static Variables

    /// How long each button stays in a bar that runs out of room. A command a
    /// person added goes after the ones Crest began with.
    private static let ranks: [BrowserCommand: MobileBrowserControlPlacement.Rank] = [
        .back: .navigation, .forward: .navigation, .reloadOrStop: .navigation, .toggleSidebar: .navigation,
        .newTab: .newTab, .showSiteControls: .pageActions, .sharePage: .pageActions,
        .newPrivateWindow: .privateBrowsing, .toggleLibrary: .library, .openSettings: .settings,
    ]

    // MARK: - Variables

    let pieces: [LayoutPiece]
    let placement: ToolbarItemPlacement
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.mobileBrowserCommandContext) private var commands

    /// The pieces that are buttons there, and each shown button of a group on
    /// its own but while the group is arranged. Down the window's side the
    /// editor draws them itself while it is open.
    private var buttons: [LayoutPiece] {
        if context.isArranging { return controlPlacement.runsDownSide ? [] : pieces.filter(\.isColumnButton) }
        return pieces.flatMap { $0.isGroup ? context.shownButtons(of: $0, commands: commands) : [$0] }
            .filter(\.isColumnButton)
    }

    // MARK: - Actions - Drawing

    var body: some ToolbarContent {
        ForEach(buttons) { piece in
            ToolbarItem(placement: placement) {
                MobileLayoutColumnButton(piece: piece, context: context)
            }
            .collapsing(at: piece.command.flatMap { Self.ranks[$0] } ?? .settings)
        }
    }
}

/// One button of the column, or its editing menu while the window is being
/// arranged.
private struct MobileLayoutColumnButton: View {
    let piece: LayoutPiece
    let context: MobileLayoutPieceContext

    var body: some View {
        if context.isArranging {
            MobileLayoutColumnMenu(piece: piece, session: context.model.windowLayout.editing)
        } else {
            MobileLayoutPieceView(piece: piece, form: .column, context: context)
        }
    }
}

extension LayoutPiece {
    // MARK: - Actions - Reading

    /// Whether the system's column shows the piece, as a button: a command, a
    /// group of them, or the Spaces.
    var isColumnButton: Bool { standsAsButton || kind == .spaceSelector || kind == .spaceSwitcher }
}
