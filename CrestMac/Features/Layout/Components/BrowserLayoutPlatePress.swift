import SwiftUI

/// A press on a layout control that opens a list, or on the list's own row
/// for the control, which may travel into the list and pick the row it lets
/// go over, as a menu's does. A press that stays put is a click, which opens
/// the list or closes the list it found open. The button it lies on stays
/// for VoiceOver and the keyboard.
struct BrowserLayoutPlatePress: ViewModifier {
    // MARK: - Static Variables

    /// How far a press may move and still be a click.
    static let clickSlop: CGFloat = 4

    // MARK: - Variables

    let presentation: BrowserLayoutPlatePresentation
    /// Where the control stands in the window, and how, which the list grows
    /// out of.
    let frame: CGRect
    let form: BrowserLayoutPieceForm
    let select: (UUID) -> Void

    /// Whether a press is held, which ends with it however it ends.
    @GestureState private var isHeld = false

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($isHeld) { _, isHeld, _ in isHeld = true }
                    .onChanged { drag in presentation.press(at: drag.location, from: frame, form: form) }
                    .onEnded { drag in
                        let travelled = hypot(drag.translation.width, drag.translation.height) > Self.clickSlop
                        presentation.release(at: drag.location, travelled: travelled, select: select)
                    }
            )
            // A press the system takes away marks no row afterward.
            .onChange(of: isHeld) { _, isHeld in
                if !isHeld { presentation.endPress() }
            }
    }
}
