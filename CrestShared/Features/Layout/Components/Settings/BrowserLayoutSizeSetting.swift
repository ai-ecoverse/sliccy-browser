import SwiftUI

/// The size of the piece picked in the layout editor, in its column: its
/// cells, what it stands at, and the sizes it takes each way it may change.
struct BrowserLayoutSizeSetting: View {
    // MARK: - Variables

    let size: LayoutSizeControl
    let piece: LayoutPiece
    let session: any BrowserLayoutEditing

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutSettingsSection(title: LayoutPieceSetting.size.title, readout: readout) {
            BrowserLayoutEditorSizeCells(
                across: size.across.least...size.across.most, down: size.down.least...size.down.most,
                size: (size.takenAcross, size.takenDown), pick: pick)
            Text(range)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Gives the piece the size picked, each way it may change. One that
    /// reaches a side's far end takes what it is left, as the core keeps it.
    private func pick(across: Int, down: Int) {
        guard !size.isRun else { return session.resize(piece.sized(units: across, grows: false)) }
        session.resize(
            piece.sized(
                units: size.rows == nil ? nil : down, grows: size.rows == nil ? nil : false,
                breadth: size.columns == nil ? nil : across))
    }

    // MARK: - Actions - Reading

    /// What the piece takes: its columns, its rows or both, or that it grows.
    private var readout: String {
        guard let columns = size.standsColumns else {
            return size.grows ? String(localized: "Grows") : size.standsRows.map(Self.rows) ?? ""
        }
        guard let rows = size.standsRows else {
            return size.grows ? String(localized: "Grows") : Self.columns(columns)
        }
        guard size.grows else { return String(localized: "\(columns) × \(rows)") }
        return String(AttributedString(localized: "^[\(columns) column](inflect: true), grows").characters)
    }

    private var range: String {
        // A size the pins hold at its most reads as that one size.
        let across = size.columns.map {
            $0.least == $0.most ? Self.columns($0.least) : String(localized: "\($0.least)–\($0.most) columns")
        }
        let down = size.rows.map {
            $0.least == $0.most ? Self.rows($0.least) : String(localized: "\($0.least)–\($0.most) rows")
        }
        return [across, down].compactMap { $0 }.joined(separator: " · ")
    }

    private static func columns(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) column](inflect: true)").characters)
    }

    private static func rows(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) row](inflect: true)").characters)
    }
}
