import SwiftUI

/// The Spaces Space settings edits, one row each in picker order, a Sub-Space
/// indented under its primary. Tapping a row edits that Space, as choosing its
/// crest in the group's crest row does; a long press opens its menu, which
/// moves it, changes its group or deletes it.
struct MobileSpaceSelectionSection: View {
    let browser: BrowserStore
    @Binding var selectedSpaceID: UUID?
    let follower: BrowserSpaceMenuFollower

    var body: some View {
        Section {
            ForEach(browser.spaceGroups.flatMap { $0 }) { space in
                row(space)
            }

            HStack {
                Text("Order")
                Spacer()
                BrowserSpaceOrderControls(browser: browser, spaceID: selectedSpaceID)
                BrowserSpaceAddButton {
                    do throws(Rejection) {
                        try browser.addSpace()
                        selectedSpaceID = browser.selectedSpaceID
                    } catch {
                        BrowserNoticeCenter.shared.post(.failure(error.explanation))
                    }
                }
            }
        } header: {
            Text("Spaces")
        }
    }

    private func row(_ space: SpaceModel) -> some View {
        let isSelected = space.id == selectedSpaceID
        return Button {
            selectedSpaceID = space.id
        } label: {
            HStack {
                BrowserSpaceIdentityLabel(space: space)
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, browser.isSubSpace(space) ? BrowserSidebarMetrics.subSpaceIndent : 0)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(BrowserMobileAccessibilityID.spaceSettingsRow(space.id))
        .contextMenu {
            BrowserSpaceSettingsMenuRows(space: space, follower: follower) {
                SpaceSettingsMenu(workspaceID: $0, windowID: $1, spaceID: $2)
            }
        }
    }
}
