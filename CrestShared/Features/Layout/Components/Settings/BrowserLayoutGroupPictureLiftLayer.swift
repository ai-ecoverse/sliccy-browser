import SwiftUI

/// Draws the button carried in a group's picture over the whole editor, where
/// the pointer has it. Let go, it goes from there to its place, and only the
/// motion here moves it. The two are one frame over the picture, which itself
/// stands still, so a place that changes on the way only turns that one motion.
struct BrowserLayoutGroupPictureLiftLayer: ViewModifier {
    // MARK: - Variables

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(BrowserLayoutGroupPictureButton.LiftKey.self) { lift in
            if let lift { button(lift) }
        }
    }

    private func button(_ lift: BrowserLayoutGroupPictureButton.Lift) -> some View {
        GeometryReader { proxy in
            let picture = proxy[lift.picture]
            BrowserLayoutGroupPictureLiftedButton(
                button: lift.button, isPicked: lift.isPicked, reading: layoutDirection, frame: lift.frame
            )
            .animation(
                lift.isCarried ? nil : CrestMotion.dragReorder.framePaced.unlessReducingMotion(reduceMotion),
                value: lift.frame
            )
            .offset(x: picture.minX, y: picture.minY)
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
