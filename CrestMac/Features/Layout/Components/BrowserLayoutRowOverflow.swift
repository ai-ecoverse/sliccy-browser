//
//  BrowserLayoutRowOverflow.swift
//  CrestMac
//

import SwiftUI

/// The More button at the end of a row too narrow for all its pieces, whose
/// menu does what the folded pieces do. A piece with nothing to do from a
/// menu, such as a title or a spacer, folds away without a row of its own,
/// and the button shows only while a folded piece has a row. Pinned
/// extensions stay in Site Controls, which never folds.
struct BrowserLayoutRowOverflow: View {
    // MARK: - Variables

    /// The pieces the row folded, in the row's order.
    let folded: [LayoutPiece]
    let context: BrowserLayoutPieceContext

    @Environment(\.browserWindowCommands) private var windowCommands
    @Environment(\.browserLayoutGrid) private var grid
    @Environment(\.browserLayoutHiddenButtons) private var hiddenButtons

    /// The folded pieces the menu has a row for, a group's buttons each with
    /// one of their own: those that work from a menu and aren't left out.
    private var acting: [LayoutPiece] {
        folded.filter { context.plan.offeredInMore.contains($0.id) }.flatMap { piece in
            guard piece.isGroup else { return [piece] }
            return piece.buttons.filter { button in
                button.part.command?.button?.view.worksFromMenu == true && hiddenButtons?.leavesOut(button) != true
            }
        }
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Menu {
            Group {
                ForEach(acting) { piece in
                    item(for: piece.part)
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: CGSize(width: grid.column, height: BrowserLayoutGrid.plateHeight))
        )
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("More"))
        .accessibilityIdentifier("browser-layout-row-overflow")
        // The button stays mounted while nothing folds, so the row knows its
        // width before the first piece folds.
        .opacity(acting.isEmpty ? 0 : 1)
        .allowsHitTesting(!acting.isEmpty)
        .disabled(acting.isEmpty)
        .accessibilityHidden(acting.isEmpty)
    }

    // MARK: - Actions - Items

    /// What the menu does for a folded piece that is `part`, as its component
    /// says: a button runs its command, the field opens the palette, and the
    /// Space's pins and the ways between Spaces list what they hold.
    private func item(for part: BrowserLayoutPart) -> some View {
        BrowserLayoutComponentRegistry(
            part.kind,
            .foldedItem(
                BrowserLayoutFoldedPiece(
                    part: part, context: context, commands: windowCommands)))
    }
}
