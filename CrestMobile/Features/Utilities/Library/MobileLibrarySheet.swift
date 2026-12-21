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
    @Bindable private var appearance = BrowserDeviceAppearanceStore.shared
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

    private var actions: BrowserUtilityListActions {
        BrowserUtilityListActions(
            restoreArchivedTab: { tabID, _ in restoreArchivedTab(tabID) },
            restoreSyncedTabs: restoreSyncedTabs,
            openHistoryEntry: { entry, _ in openHistoryEntry(entry) },
            downloadDestinations: MobileBrowserFilePresenter.downloadDestinations,
            performDownloadAction: performDownloadAction
        )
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

    private func restoreArchivedTab(_ tabID: UUID) {
        guard space != nil, browser.restoreArchivedTab(tabID, matching: request.assignment) else { return }
        selectTab(tabID)
        dismiss()
    }

    private func restoreSyncedTabs(_ restore: SyncedTabRestore, matching assignment: BrowserSpaceRuntimeAssignment) {
        guard assignment == request.assignment, space != nil,
            browser.restoreSyncedTabs(restore, matching: assignment)
        else { return }
        selectTab(restore.tabID)
        dismiss()
    }

    private func openHistoryEntry(_ entry: HistoryEntryState) {
        guard space != nil, let url = URL(string: entry.url) else { return }
        openURL(url)
        dismiss()
    }

    // MARK: - Actions - Downloads

    private func performDownloadAction(
        _ action: BrowserUtilityDownloadAction,
        matching rowAssignment: BrowserSpaceRuntimeAssignment
    ) {
        guard rowAssignment == request.assignment,
            let item = action.downloadItem(
                matching: request.assignment, in: browser, accessController: spaceAccess,
                itemsForProfile: pages.downloadCenter.items(for:))
        else { return }
        action.perform(on: self, for: item, matching: request.assignment)
    }
}

// MARK: - Actions - Downloads

extension MobileLibrarySheet: BrowserDownloadActionPerformer {
    func openDownload(_ item: DownloadState, in destination: BrowserUtilityDownloadDestination) {
        pages.openDownload(item.id, in: destination)
    }

    func retryDownload(_ item: DownloadState, matching assignment: BrowserSpaceRuntimeAssignment) {
        pages.downloadCenter.retryAutomaticDownload(item.id, matching: assignment) { expectedAssignment in
            browser.unlockedSpace(matching: expectedAssignment, accessController: spaceAccess) != nil
        }
    }

    func pauseDownload(_ item: DownloadState) {
        pages.downloadCenter.pause(item.id)
    }

    func resumeDownload(_ item: DownloadState) {
        pages.downloadCenter.resume(item.id)
    }

    func cancelDownload(_ item: DownloadState) {
        pages.cancelDownload(item.id)
    }

    func clearDownload(_ item: DownloadState) {
        pages.clearDownload(item.id)
    }
}
