import SwiftUI

/// Tells the shell's stage where a part of the card that takes presses
/// stands. It does nothing off a stage.
struct BrowserTransientStagePartReport: ViewModifier {
    let part: BrowserTransientStagePart

    @Environment(\.browserTransientStagePart) private var report

    func body(content: Content) -> some View {
        if let report {
            content.onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BrowserTransientStagePart.spaceName))
            } action: {
                report(part, $0)
            }
        } else {
            content
        }
    }
}
