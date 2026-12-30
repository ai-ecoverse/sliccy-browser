import SwiftUI

extension View {
    /// Lights `shape` where the person looks on visionOS. An app never learns
    /// where that is, so its own hover state answers only a pointer there and
    /// the system draws the highlight. Elsewhere the control's hover state
    /// draws its own.
    func crestGazeHover(in shape: some Shape, isEnabled: Bool = true) -> some View {
        #if os(visionOS)
            contentShape(.hoverEffect, shape)
                .hoverEffect(isEnabled: isEnabled)
        #else
            self
        #endif
    }
}
