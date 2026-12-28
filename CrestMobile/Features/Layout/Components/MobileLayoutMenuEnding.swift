import SwiftUI

/// The rows every held button of the layout ends with.
struct MobileLayoutMenuEnding: View {
    // MARK: - Variables

    let context: MobileLayoutPieceContext

    var body: some View {
        Section {
            Button(BrowserCommand.customizeLayout, action: context.model.customizeLayout)
            Button(BrowserCommand.openSettings, action: context.model.openSettings)
        }
        .crestMenuActionLabelStyle()
        .tint(.primary)
    }
}
