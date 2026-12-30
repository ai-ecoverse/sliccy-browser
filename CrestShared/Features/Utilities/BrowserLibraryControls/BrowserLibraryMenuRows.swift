import SwiftUI

/// The rows of a Space's Library button's menu, which the core lays out for
/// the device: the lists it opens on their own.
struct BrowserLibraryMenuRows: View {
    // MARK: - Variables

    let browser: BrowserStore
    let assignment: BrowserSpaceRuntimeAssignment

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuContent(browser: browser, assignment: assignment) { [browser, assignment] _ in
            LibraryMenu(
                workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: assignment.spaceID)
        }
    }
}
