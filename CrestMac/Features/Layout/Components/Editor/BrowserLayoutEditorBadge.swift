import SwiftUI

/// A small paper disc on a corner of something in the layout editor,
/// holding one glyph in ink: the check on a component the layout already
/// holds, or the minus that takes a piece out. Paper in either appearance,
/// so it reads on a Space's colours and on the tray alike.
struct BrowserLayoutEditorBadge: View {
    // MARK: - Static Variables

    static let size: CGFloat = 18

    // MARK: - Variables

    let symbol: String

    // MARK: - Actions - Presentation

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(CrestBrandPalette.ink)
            .frame(width: Self.size, height: Self.size)
            .background { Circle().fill(CrestBrandPalette.paper) }
            .crestElevation(.control)
            .accessibilityHidden(true)
    }
}
