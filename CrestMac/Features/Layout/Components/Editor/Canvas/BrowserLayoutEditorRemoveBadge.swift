import SwiftUI

/// The badge on the piece the pointer rests on in the layout editor, which
/// takes the piece out of the layout. The canvas takes the press on it.
struct BrowserLayoutEditorRemoveBadge: View {
    // MARK: - Static Variables

    static let size = BrowserLayoutEditorBadge.size

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutEditorBadge(symbol: "minus")
    }
}
