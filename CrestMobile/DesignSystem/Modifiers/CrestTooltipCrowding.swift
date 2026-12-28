import SwiftUI

/// The system places every tooltip on the iPhone and iPad, so a crowd of
/// controls needs nothing of its own there.
struct CrestTooltipCrowding: ViewModifier {
    let axis: Axis?

    func body(content: Content) -> some View { content }
}
