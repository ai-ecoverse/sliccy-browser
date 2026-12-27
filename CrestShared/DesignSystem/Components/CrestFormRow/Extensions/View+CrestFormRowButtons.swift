import SwiftUI

extension View {
    /// Keeps the buttons in a form row to their own taps. A touch form row
    /// otherwise presses every button with no style of its own, wherever the
    /// row is tapped. The Mac's rows never do, so buttons there keep the
    /// system's look.
    @ViewBuilder func crestFormRowButtons() -> some View {
        #if os(iOS)
            buttonStyle(.borderless)
        #else
            self
        #endif
    }
}
