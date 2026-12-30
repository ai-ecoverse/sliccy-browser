import Foundation
import SwiftUI

struct BrowserDownloadRowAction: View {
    let row: DownloadRowPresentation
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    /// Engine capabilities offer pause or recovery beside the phase's action.
    var body: some View {
        if let action = row.secondaryAction { button(for: action) }
        if row.primaryAction.opensDestinations {
            if !row.finishedDestinations.isEmpty {
                BrowserDownloadFinishedAction(action: row.primaryAction, downloadID: row.download.id)
            }
        } else {
            button(for: row.primaryAction)
        }
    }

    private func button(for action: DownloadRowAction) -> some View {
        Button(action.title, systemImage: action.symbol, role: action.isDestructive ? .destructive : nil) {
            actions.performDownloadAction(row.download.id, action, assignment)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .frame(
            width: BrowserUtilitySwitcherLayout.buttonSize,
            height: BrowserUtilitySwitcherLayout.buttonSize
        )
    }
}

#if DEBUG
    #Preview("Download actions") {
        let core = CrestCore()
        core.addShowcaseDownloads(profileID: BrowserUtilityListPreviewFixture.assignment.profileID)
        return VStack {
            ForEach(core.state.downloadRows, id: \.download.id) { row in
                BrowserDownloadRowAction(
                    row: row, assignment: BrowserUtilityListPreviewFixture.assignment,
                    actions: BrowserUtilityListActions())
            }
        }.padding()
    }
#endif
