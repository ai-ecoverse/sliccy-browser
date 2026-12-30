import SwiftUI

/// A button of a group off its place in the picture, over everything else in
/// the editor. Where it stands and how large it is move as one frame, so one
/// that lands in a part of another size goes straight there from where it was
/// let go.
struct BrowserLayoutGroupPictureLiftedButton: View, Animatable {
    // MARK: - Variables

    let button: LayoutPiece
    let isPicked: Bool
    /// The way the window reads, which the button draws in and its frame
    /// never counts by.
    let reading: LayoutDirection
    /// Where it stands over the picture, counted from the picture's left edge.
    nonisolated var frame: CGRect

    nonisolated var animatableData: CGRect.AnimatableData {
        get { frame.animatableData }
        set { frame.animatableData = newValue }
    }

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutGroupPictureButton(button: button, isPicked: isPicked, size: frame.size)
            .environment(\.layoutDirection, reading)
            .offset(x: frame.minX, y: frame.minY)
            // Only the frame moves it. What changes with it, as the plate and
            // ring do once it is picked, stands in that frame at once.
            .transaction { $0.animation = nil }
    }
}
