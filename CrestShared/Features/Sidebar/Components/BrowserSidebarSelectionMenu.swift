import SwiftUI

struct BrowserSidebarSelectionMenu: View {

    let item: BrowserSelectionItemID
    let browser: BrowserStore
    let spaceID: UUID
    let placement: TabPlacement?
    @Environment(\.browserInteractionCapabilities) private var capabilities

    var body: some View {
        if capabilities.allowsMultiSelection {
            Divider()
            Button("Add to Selection", systemImage: "plus.circle") {
                browser.tabMultiSelection.click(
                    item,
                    units: BrowserSidebarSelection.itemUnits(in: browser), command: true)
            }
            Button {
                BrowserSidebarSelection.selectAll(in: browser, spaceID: spaceID, sections: placement.map { Set([$0]) })
            } label: {
                switch item {
                case .tab: Label("Select All Tabs", systemImage: "checkmark.circle")
                case .folder: Label("Select All Items", systemImage: "checkmark.circle")
                }
            }
        }
    }
}
