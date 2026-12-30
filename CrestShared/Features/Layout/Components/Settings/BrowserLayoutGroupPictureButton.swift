import SwiftUI

/// A button of a group as its picture draws it: its symbol on a plate the size
/// of its part of the room, ringed while it is picked. The picture draws each
/// in its place, and the editor the one being carried over everything else.
struct BrowserLayoutGroupPictureButton: View {
    // MARK: - Static Variables

    private static let symbolSize: CGFloat = 17
    /// The ring round the picked button, as the canvas rings a picked piece.
    private static let ringWidth: CGFloat = 2

    // MARK: - Variables

    let button: LayoutPiece
    let isPicked: Bool
    let size: CGSize

    // MARK: - Actions - Presentation

    var body: some View {
        Image(systemName: button.part.symbol)
            .font(.system(size: Self.symbolSize, weight: .medium))
            .frame(width: size.width, height: size.height)
            .modifier(BrowserLayoutEditorHidingMark(isOn: button.hides))
            .crestInteractiveSurface(
                isSelected: isPicked, isHovering: false, cornerRadius: CrestRadius.control, showsRestingSurface: true
            )
            .overlay {
                if isPicked {
                    RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
                        .strokeBorder(.primary, lineWidth: Self.ringWidth)
                }
            }
            // The plate is another view once the button is picked, which a
            // drop does as it moves. The symbol, plate and ring take their
            // place as one, so none of them travels on its own.
            .geometryGroup()
    }
}

// MARK: - Types

extension BrowserLayoutGroupPictureButton {
    /// A button off its place in the picture: carried, or on its way back into
    /// one. The settings scroll and clip what they hold, so the editor draws it
    /// for the picture, past the settings' edge.
    struct Lift {
        let button: LayoutPiece
        let isPicked: Bool
        /// Whether the pointer still holds it.
        let isCarried: Bool
        /// The picture it belongs to.
        let picture: Anchor<CGRect>
        /// Where it stands over the picture, or where the pointer has it,
        /// counted from the picture's left edge whichever way the window reads.
        let frame: CGRect
    }

    struct LiftKey: PreferenceKey {
        static var defaultValue: Lift? { nil }

        static func reduce(value: inout Lift?, nextValue: () -> Lift?) {
            value = value ?? nextValue()
        }
    }
}
