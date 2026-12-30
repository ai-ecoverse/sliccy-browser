import SwiftUI

/// The window's buttons as the layout editor draws them: three lights where
/// the window's own stand, which hide while it edits. In cells too tight
/// for that they draw together, so all three always show.
struct BrowserLayoutWindowButtonsGlyph: View {
    // MARK: - Static Variables

    /// The size of each of AppKit's buttons, and the room between them, so
    /// the lights stand where the window's own do from their columns'
    /// start.
    private static let diameter: CGFloat = 14
    private static let spacing: CGFloat = 9

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: 0) {
            room(BrowserLayoutPlan.windowButtonsStart - BrowserLayoutGrid.inset)
            ForEach(0..<3, id: \.self) { index in
                if index > 0 { room(Self.spacing) }
                Circle()
                    .fill(Color.primary.opacity(0.28))
                    .frame(width: Self.diameter, height: Self.diameter)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    /// Room as wide as `width`, which gives way where the cells are tight.
    private func room(_ width: CGFloat) -> some View {
        Color.clear.frame(minWidth: 0, maxWidth: width).frame(height: Self.diameter)
    }
}
