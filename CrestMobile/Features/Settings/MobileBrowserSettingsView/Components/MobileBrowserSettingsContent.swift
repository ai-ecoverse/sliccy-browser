import SwiftUI

struct MobileBrowserSettingsContent: View {
    // MARK: - Static Variables

    /// The narrowest Settings that shows its list beside the page. Narrower,
    /// it shows one at a time, as beside a docked sidebar on an upright iPad.
    private static let sideBySideMinimumWidth: CGFloat = 700

    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    @Bindable var state: MobileBrowserSettingsState

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss
    @Environment(\.browserSettingsIsTab) private var isInTab
    @Environment(\.mobileBrowserSideToolbarIsHosted) private var windowIsInStack

    var body: some View {
        GeometryReader { proxy in
            if horizontalSizeClass == .regular {
                MobileBrowserRegularSettingsLayout(
                    browser: browser,
                    pages: pages,
                    spaceAccess: spaceAccess,
                    dataDeleter: dataDeleter,
                    state: state,
                    showsListBesidePage: proxy.size.width >= Self.sideBySideMinimumWidth,
                    dismiss: isInTab ? nil : { dismiss() }
                )
            } else if isInTab && windowIsInStack {
                // Folding iPhone Duo moves Settings from its tab to a sheet a
                // moment later. A stack here until then would hand the open
                // page to the window's own stack, which would keep it.
                Color.clear
            } else {
                MobileBrowserCompactSettingsLayout(
                    browser: browser,
                    pages: pages,
                    spaceAccess: spaceAccess,
                    dataDeleter: dataDeleter,
                    state: state,
                    dismiss: isInTab ? nil : { dismiss() }
                )
            }
        }
    }
}

struct MobileBrowserSettingsToolbar: ToolbarContent {
    let dismiss: (() -> Void)?

    var body: some ToolbarContent {
        if let dismiss {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", action: dismiss)
            }
        }
    }
}
