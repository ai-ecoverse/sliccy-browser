import SwiftUI

/// The settings of the piece picked in the layout editor: its name and where
/// it stands, each setting the core describes there, what is true of it, and
/// the way out of the layout.
struct BrowserLayoutPieceSettings<Looks: View>: View {
    // MARK: - Variables

    let piece: LayoutPiece
    /// What holds it: a side, a bar or a corner.
    let holder: LocalizedStringResource
    let session: any BrowserLayoutEditing
    /// What else the platform has a person choose of the piece, under its name.
    @ViewBuilder var looks: Looks

    // MARK: - Actions - Presentation

    var body: some View {
        let described = session.description(of: piece.id)
        let words = session.words(for: piece)
        BrowserLayoutSettingsHeader(
            symbol: words.symbol, title: words.title, detail: Text(holder), summary: words.summary.map { Text($0) },
            back: session.letGoOfPick)
        looks
        ForEach(described?.rows ?? [], id: \.setting) { row in
            BrowserLayoutPieceSetting(row: row, piece: piece, session: session)
        }
        about(held: described?.pinsHeld)
        if session.mayRemove(piece) {
            Button(role: .destructive) {
                session.remove(id: piece.id)
                session.letGoOfPick()
            } label: {
                Label(piece.isGroup ? "Remove Group" : "Remove from Layout", systemImage: "minus.circle")
            }
            .buttonStyle(.crestDestructive(tint: CrestColor.danger))
            .fixedSize()
        }
    }

    /// What is true of the piece: how many pins it holds where it stands,
    /// then what the core says of its kind wherever it stands. A layout that
    /// lets the piece go doesn't say it keeps one. A piece with nothing to add
    /// shows no list.
    @ViewBuilder
    private func about(held: LayoutPinsHeld?) -> some View {
        let traits = piece.kind.traits.filter { $0 != .required || !session.mayRemove(piece) }
        if held != nil || !traits.isEmpty {
            BrowserLayoutSettingsSection(title: "About") {
                VStack(alignment: .leading, spacing: CrestSpacing.small) {
                    if let held { fact(symbol: piece.kind.symbol, pinsHeldLine(held)) }
                    ForEach(traits, id: \.tag) { trait in
                        fact(symbol: trait.symbol, Text(trait.title))
                    }
                }
            }
        }
    }

    /// One thing true of a piece: its symbol, then what it says.
    private func fact(symbol: String, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: CrestSpacing.small) {
            Image(systemName: symbol)
                .frame(width: BrowserLayoutSettingsHeader.factSymbolWidth)
            text
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.secondary)
    }

    // MARK: - Actions - Reading

    private func pinsHeldLine(_ held: LayoutPinsHeld) -> Text {
        guard held.holdsMoreLarger else {
            return Text(
                "Holds ^[\(held.count) pin](inflect: true).", comment: "How many pinned tabs the piece has room for.")
        }
        return Text(
            "Holds ^[\(held.count) pin](inflect: true). Make it bigger to pin more.",
            comment: "How many pinned tabs the piece has room for, at a size it may grow past.")
    }
}
