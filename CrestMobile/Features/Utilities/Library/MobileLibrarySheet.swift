import SwiftUI

/// A Space's Library as a sheet, where the sidebar is the screen and has no
/// room beside the tabs for it: its pages, the row that picks what it lists,
/// and the list, opened on the view that was asked for. The docked sidebar
/// puts the Library up this way, and so does a narrow window when a command
/// asks for one of its lists while that sidebar is the tab viewer.
struct MobileLibrarySheet: View {
    // MARK: - Variables

    let request: MobileBrowserSidebarSpaceSheet
    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let selectTab: (UUID) -> Void
    let openURL: (URL) -> Void
    /// Opens Settings, which the sheet asks for once it has gone, since one
    /// sheet shows at a time.
    let openSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    private let appearance = BrowserDeviceAppearanceStore.shared
    @State private var surface: BrowserUtilitySurface
    @State private var searches: [BrowserUtilitySurface: String] = [:]
    /// Whether the sheet opens Settings as it goes.
    @State private var opensSettings = false

    // MARK: - Initializers

    init(
        request: MobileBrowserSidebarSpaceSheet, browser: BrowserStore, pages: MobileBrowserPageStore,
        spaceAccess: BrowserSpaceAccessController, selectTab: @escaping (UUID) -> Void,
        openURL: @escaping (URL) -> Void, openSettings: @escaping () -> Void
    ) {
        self.request = request
        self.browser = browser
        self.pages = pages
        self.spaceAccess = spaceAccess
        self.selectTab = selectTab
        self.openURL = openURL
        self.openSettings = openSettings
        _surface = State(initialValue: request.surface)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let space {
                    MobileLibraryHeader(surface: surface, space: space, choose: choose, open: open)
                        .padding(.horizontal, CrestSpacing.medium)
                        .padding(.vertical, CrestSpacing.small)
                }
                MobileUtilityList(
                    surface: surface, space: space, browser: browser, downloads: downloads,
                    searchText: searches[surface, default: ""], actions: actions, favicons: browser.core.state.favicons,
                    layout: appearance.libraryLayout)
            }
            .navigationTitle("\(spaceName) Library")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: Binding(get: { searches[surface, default: ""] }, set: { searches[surface] = $0 }),
                prompt: Text(surface.searchPrompt(in: spaceName))
            )
            .toolbar { toolbar }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: surface, initial: true) {
            acknowledgeDownloads()
        }
        .onDisappear {
            guard opensSettings else { return }
            opensSettings = false
            openSettings()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done", action: dismiss.callAsFunction)
        }
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
    }

    /// The Space the sheet is about, while it is still the selected,
    /// unlocked one.
    private var space: SpaceModel? {
        browser.selectedUnlockedSpace(matching: request.assignment, accessController: spaceAccess)
    }

    private var spaceName: String {
        space?.settings.name ?? String(localized: "Space")
    }

    private var downloads: [DownloadState] {
        guard let space else { return [] }
        return pages.downloadCenter.items(for: space.profileID)
    }

    /// The sidebar's own utility actions, which put the sheet away as they
    /// take the person to a tab.
    private var actions: BrowserUtilityListActions {
        BrowserSidebarUtilityCoordinator(
            browser: browser, pages: pages, spaceAccess: spaceAccess,
            selectTab: {
                selectTab($0)
                dismiss()
            },
            openURL: {
                openURL($0)
                dismiss()
            }
        ).actions
    }

    // MARK: - Actions - Library

    private func choose(_ view: BrowserUtilitySurface) {
        surface = view
    }

    /// Opens one of the Library's pages once the sheet has gone: Settings,
    /// the only page the Library offers here.
    private func open(_ page: BrowserLibraryPage) {
        opensSettings = true
        dismiss()
    }

    /// A list that shows downloads has shown the ones nobody had seen.
    private func acknowledgeDownloads() {
        guard surface.reads(.downloads), space != nil else { return }
        _ = pages.downloadCenter.acknowledgeItems(for: request.assignment.profileID)
    }
}
