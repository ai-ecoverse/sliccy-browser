import SwiftUI

/// A group's buttons in the room they share, each where the core places it.
/// The group only holds them together and draws nothing of its own: each
/// button is the one that stands alone elsewhere, on its own plate over its
/// own cell, and lights, presses and dims by itself. Presses meet between two
/// buttons and reach the edges of the band the group stands in, so the
/// pointer is always on one of them. As one leaves its row the others fill
/// the group, which keeps its size. The layout editor draws each button of a
/// group on a tile of its own instead.
struct BrowserLayoutActionGroup: View {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(slot.buttons, id: \.button.id) { button, place in
                BrowserLayoutCommandRenderer(slot: slot.holding(button, at: place))
                    .frame(width: place.frame.width, height: place.frame.height)
                    .transition(entrance)
                    .padding(.leading, place.frame.x)
                    .padding(.top, place.frame.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(slot.piece.title))
    }

    /// How a button comes into the group and leaves it.
    private var entrance: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: CrestMotion.entranceScale).combined(with: .opacity)
    }
}
