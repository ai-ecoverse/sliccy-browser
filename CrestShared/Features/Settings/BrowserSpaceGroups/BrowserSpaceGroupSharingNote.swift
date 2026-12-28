import SwiftUI

/// The note at the end of a pane whose settings a Space's whole group shares,
/// shown while the Space belongs to a group.
struct BrowserSpaceGroupSharingNote: View {
    let browser: BrowserStore
    let spaceID: UUID?

    var body: some View {
        if let space = spaceID.flatMap({ browser.spaceModel($0) }), space.groupMembers.count > 1 {
            Section {
            } footer: {
                Text("Shared by \(browser.primary(of: space).settings.name)’s Sub-Spaces.").crestFormFootnote()
            }
        }
    }
}
