import SwiftUI

extension EnvironmentValues {
    /// Whether the row of the layout a piece stands in floats, its buttons on
    /// glass of their own.
    @Entry var mobileLayoutRowFloats = false
}

/// One piece of glass under a run of buttons, or a piece as large as one, where
/// their row floats.
struct MobileLayoutRunGlass: ViewModifier {
    @Environment(\.mobileLayoutRowFloats) private var floats

    func body(content: Content) -> some View {
        if floats {
            content.crestGlass(in: .capsule)
        } else {
            content
        }
    }
}
