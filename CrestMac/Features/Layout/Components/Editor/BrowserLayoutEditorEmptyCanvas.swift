import SwiftUI

/// The empty room of the layout editor's canvas, round and between what it
/// holds: a click on it lets go of what is picked. It is a button, as the
/// editor's other controls are, so a press on it is never taken for one on
/// what lies under the canvas.
struct BrowserLayoutEditorEmptyCanvas: View {
    let session: BrowserLayoutEditorSession

    var body: some View {
        Button {
            session.selected = nil
        } label: {
            Color.clear
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityHidden(true)
    }
}
