import SwiftUI

struct MobileBrowserSidebarContent: View {
    // MARK: - Variables

    let configuration: MobileBrowserSidebarContentConfiguration

    /// The tab group opened from its card in one of this sidebar's lists.
    @Environment(MobileOpenFolder.self) private var openFolder

    /// Whether the person sees the tab list, which a page and the Library
    /// cover.
    private var listIsShown: Bool {
        configuration.listIsOnScreen && !configuration.spaceActionsConfiguration.libraryIsOpen
    }

    // MARK: - Body

    var body: some View {
        MobileBrowserSidebarBottomChromeLayout(configuration: configuration) {
            MobileBrowserSidebarPager(configuration: configuration)
        }
        // Everything under an open group is out of reach, for a finger, a drag
        // and VoiceOver.
        .environment(\.browserDragSourcesAreCovered, openFolder.isOpen)
        .allowsHitTesting(!openFolder.isOpen)
        .accessibilityHidden(openFolder.isOpen)
        .overlay { MobileOpenFolderOverlay(configuration: configuration) }
        .environment(\.openGroup, openFolder.group)
        .environment(
            \.openFolder,
            BrowserOpenFolderAction(owner: openFolder) { [openFolder] origin in openFolder.open(origin) }
        )
        // A window that folds or narrows can bring this list in already
        // covered, in place of the one that picked.
        .onChange(of: listIsShown, initial: true) { _, isShown in
            if !isShown { stopPicking() }
        }
    }

    // MARK: - Actions - Picking

    /// Ends picking as the list that shows it goes out of sight.
    private func stopPicking() {
        let selection = configuration.context.browser.tabMultiSelection
        if selection.isPicking { selection.clear() }
    }
}
