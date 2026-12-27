import SwiftUI

struct BrowserSidebarDensityFont: ViewModifier {
    let scale: Double
    let supportsTouch: Bool
    /// How many points the text is larger than the shell's own, or smaller
    /// where it is negative.
    var sizeStep: CGFloat = 0
    /// The text's weight, or nil for the shell's own.
    var weight: Font.Weight? = nil
    @ScaledMetric(relativeTo: .body) private var textSizeScale = 1.0

    /// Whether the text is just the shell's own, which the row's font already
    /// gives it.
    private var isStandard: Bool { scale == 1 && sizeStep == 0 && weight == nil }

    func body(content: Content) -> some View {
        let size =
            (BrowserSidebarDensity.bodySize(touch: supportsTouch) + sizeStep)
            * textSizeScale * BrowserSidebarDensity(scale).contentScale
        content.font(isStandard ? nil : .system(size: size, weight: weight))
    }
}
