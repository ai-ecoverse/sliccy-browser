import SwiftUI

/// The content seam used by both single cards and Split View, on every shell.
/// The surrounding layout owns identity, geometry, focus, and placement.
struct BrowserNativeTabHost: View {
    let tab: TabStateModel
    let space: SpaceModel
    /// The shell's floating controls remain outside native scrolling content.
    var bottomChromeHeight: CGFloat = 0
    @Environment(\.browserSettingsTabContent) private var settingsContent
    @Environment(\.browserNativeTabActions) private var actions
    @Environment(\.browserNativeTabs) private var nativeTabs

    var body: some View {
        Group {
            if let content = tab.nativeTabContent,
                let runtime = nativeTabs?.runtime(matching: assignment, content: content)
            {
                switch tab.nativeView {
                case .gettingStarted?:
                    BrowserGettingStartedTabAdapter(runtime: runtime, bottomChromeHeight: bottomChromeHeight) { url in
                        actions.openURL(assignment, content, url)
                    }
                case .settings?:
                    if let settingsContent {
                        settingsContent.makeView(runtime)
                            .environment(
                                \.browserOpenWebsite,
                                BrowserOpenWebsiteAction { url in actions.openURL(assignment, content, url) })
                    } else {
                        ContentUnavailableView("Settings unavailable", systemImage: "gearshape")
                    }
                default:
                    ContentUnavailableView(
                        "This tab needs a newer Crest", systemImage: "square.stack.3d.up",
                        description: Text("Its content is still saved. Update Crest to open it.")
                    )
                }
            }
        }
        .id(tab.nativeTabContent.flatMap { nativeTabs?.runtime(matching: assignment, content: $0)?.id })
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaPadding(.bottom, bottomChromeHeight)
    }

    private var assignment: BrowserTabRuntimeAssignment {
        BrowserTabRuntimeAssignment(tabID: tab.id, spaceID: space.id, profileID: space.profileID)
    }
}

/// Native views can ask the shell to open a website, but cannot borrow a page
/// pool, switch profiles, or navigate whichever tab happens to be focused later.
/// Actions made for the same browser and access controller act alike, so they
/// count as equal: the shell makes them again each time it draws a page, and
/// the native views below them are not drawn again for that.
struct BrowserNativeTabActions: Equatable {
    // MARK: - Variables

    var openURL: @MainActor (BrowserTabRuntimeAssignment, BrowserNativeTabContent, URL) -> Void = { _, _, _ in }
    /// The browser and access controller the actions act through.
    private var owners: [ObjectIdentifier] = []

    // MARK: - Initializers

    /// `didOpenURL` must act alike for every action made for the same
    /// `browser`, as the window's own page pool does.
    @MainActor
    init(browser: BrowserStore, spaceAccess: BrowserSpaceAccessController, didOpenURL: @escaping @MainActor () -> Void)
    {
        owners = [ObjectIdentifier(browser), ObjectIdentifier(spaceAccess)]
        openURL = { source, content, url in
            guard
                let space = browser.selectedUnlockedSpace(
                    matching: BrowserSpaceRuntimeAssignment(spaceID: source.spaceID, profileID: source.profileID),
                    accessController: spaceAccess),
                space.shownTab(source.tabID)?.nativeTabContent == content,
                url.webScheme != nil
            else { return }
            browser.openNewTab(url: url, in: space.id, selecting: true, opening: .link)
            didOpenURL()
        }
    }

    init() {}

    // MARK: - Actions

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.owners == rhs.owners
    }
}

private struct BrowserNativeTabActionsKey: EnvironmentKey {
    static let defaultValue = BrowserNativeTabActions()
}

extension EnvironmentValues {
    var browserNativeTabActions: BrowserNativeTabActions {
        get { self[BrowserNativeTabActionsKey.self] }
        set { self[BrowserNativeTabActionsKey.self] = newValue }
    }
}
