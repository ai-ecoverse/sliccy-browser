import SwiftUI

/// What stands in for the artwork of something playing that has none: a
/// note on a quiet tile, the same on the card, on its compact face and
/// across a bar.
struct BrowserSidebarWidgetArtworkPlaceholder: View {
    // MARK: - Variables

    let size: CGFloat

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius, style: .continuous)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        Image(systemName: "music.note")
            .font(.headline.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
            .background(.quaternary, in: shape)
            .overlay {
                shape.stroke(
                    Color.primary.opacity(BrowserSidebarWidgetDeckStyle.hairlineStrokeOpacity),
                    lineWidth: BrowserSidebarWidgetDeckStyle.cardStrokeWidth)
            }
            .accessibilityHidden(true)
    }
}
