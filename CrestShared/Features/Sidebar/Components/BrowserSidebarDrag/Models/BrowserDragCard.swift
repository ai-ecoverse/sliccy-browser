import SwiftUI

/// The whole card a view stands as, for a drag that starts there to carry in
/// place of the picture of a row. A view in a pile shows only a strip of it.
/// It draws as an image, so it stands for a card of any kind.
struct BrowserDragCard {
    // MARK: - Variables

    private let draw: @MainActor (_ environment: EnvironmentValues, _ scale: CGFloat) -> CGImage?

    // MARK: - Initializers

    /// The card `content` draws, as large as it lays itself out.
    init<Content: View>(@ViewBuilder _ content: @escaping @MainActor () -> Content) {
        draw = { environment, scale in
            let renderer = ImageRenderer(content: content().environment(\.self, environment))
            renderer.scale = scale
            return renderer.cgImage
        }
    }

    // MARK: - Actions - Drawing

    /// The card as it stands now where `environment` holds, at `scale` pixels
    /// to a point.
    @MainActor
    func image(in environment: EnvironmentValues, scale: CGFloat) -> CGImage? {
        draw(environment, scale)
    }
}

extension EnvironmentValues {
    /// The card a drag that starts in the view carries, or nil where it lifts
    /// a row or a tile.
    @Entry var browserDragCard: BrowserDragCard?
}
