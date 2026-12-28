#if SLICCY
    import SwiftUI

    /// Sends a tab to an app on a Mac, in the tab's menu.
    struct SliccySendToMacMenu: View {
        // MARK: - Variables

        let browser: BrowserStore
        let tab: TabStateModel
        var sharing = SliccyTabSharing.shared

        // MARK: - Actions - Drawing

        var body: some View {
            if !browser.isPrivateBrowsing, !sharing.receivers.isEmpty, let address = tab.address {
                Menu {
                    ForEach(sharing.receivers) { receiver in
                        Button {
                            // An address leaving the app goes through Super Copy.
                            guard let cleaned = browser.core.linkToCopy(address).url else { return }
                            Task { await sharing.send(cleaned, title: tab.shownTitle, to: receiver.id) }
                        } label: {
                            Label(receiver.label, systemImage: "laptopcomputer")
                        }
                    }
                    .crestMenuActionLabelStyle()
                } label: {
                    Label("Send to Mac", systemImage: "laptopcomputer.and.arrow.down")
                }
            }
        }
    }
#endif
