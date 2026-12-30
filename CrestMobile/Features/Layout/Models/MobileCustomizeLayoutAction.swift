import SwiftUI

/// Opens the editor of the layout a window draws now: its bar's in a narrow
/// window, the window's own in a wide one.
@MainActor
struct MobileCustomizeLayoutAction: Equatable {
    // MARK: - Variables

    let model: MobileBrowserRootModel
    /// Whether the window draws its bar's layout now.
    let editsBar: Bool
    /// Whether the window is wide, so its own layout is the one to arrange.
    let editsWindow: Bool

    // MARK: - Actions

    func callAsFunction() {
        model.customizeLayout()
    }

    /// The same for the same window, so nothing redraws for it.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.editsBar == rhs.editsBar && lhs.editsWindow == rhs.editsWindow
    }
}

extension EnvironmentValues {
    /// Nil outside a browser window.
    @Entry var customizeLayout: MobileCustomizeLayoutAction?
}
