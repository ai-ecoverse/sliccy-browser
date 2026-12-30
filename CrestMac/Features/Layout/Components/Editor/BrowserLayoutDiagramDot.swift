import SwiftUI

/// A button in a preset's picture of a layout: a dot in the Space's ink.
struct BrowserLayoutDiagramDot: View {
    // MARK: - Static Variables

    /// The thickness of every mark's line in the picture.
    static let stroke: CGFloat = 2.5

    // MARK: - Actions - Presentation

    var body: some View {
        Circle().fill(.tertiary).frame(width: Self.stroke, height: Self.stroke)
    }
}
