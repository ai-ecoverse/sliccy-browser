import SwiftUI

/// Moves rows along the window's top onto the line of the window's own
/// buttons, as today's title strip does, their band staying where it is.
struct BrowserLayoutTitleLine: ViewModifier {
    let isOn: Bool
    /// How tall the band the rows are centred in stands.
    let band: CGFloat

    @Environment(\.browserWindowControlsCenterY) private var windowControlsCenterY

    func body(content: Content) -> some View {
        content.offset(y: isOn ? (windowControlsCenterY ?? band / 2) - band / 2 : 0)
    }
}
