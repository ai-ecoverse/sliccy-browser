import SwiftUI

/// The way into the editor of a wide window's layout, for a held button of a
/// window nobody has arranged yet. The buttons of an arranged one end their
/// menus with `MobileLayoutMenuEnding`, and a narrow window's bar has rows of
/// its own.
struct MobileWindowCustomizeMenuRow: View {
    // MARK: - Variables

    @Environment(\.customizeLayout) private var customizeLayout

    var body: some View {
        if let customizeLayout, customizeLayout.editsWindow {
            Section {
                Button(BrowserCommand.customizeLayout) { customizeLayout() }
                    .disabled(customizeLayout.model.selectedSpaceIsLocked)
            }
        }
    }
}
