import Foundation

/// The shown Space's downloads as the Library button's corner offers them:
/// the new files it piles up, newest first, and the downloads its list shows,
/// the piled files first, as the core picks them. A locked Space offers none.
///
/// Opening a file from the corner, or handing it on to a folder, a page or an
/// app, marks that file alone as seen, so the next new file comes to the top
/// of the pile.
@MainActor
struct BrowserSidebarLibraryCorner {
    // MARK: - Static Variables

    /// The most the badge counts, as the core caps it.
    private static let maximumBadgeCount = 99

    // MARK: - Variables

    /// The finished files nobody has looked at that are still on disk, newest
    /// first. A file moved or deleted since never lies on the pile.
    let stacked: [DownloadRowPresentation]
    /// The downloads the button's list shows, nearest the button first: the
    /// piled files, then the newest others, whatever their phase.
    let listed: [DownloadRowPresentation]

    private let downloadCenter: BrowserDownloadCenter
    private let actions: BrowserUtilityListActions
    private let assignment: BrowserSpaceRuntimeAssignment?

    // MARK: - Initializers

    init(context: BrowserSidebarContext) {
        let downloadCenter = context.pageAccess.downloadCenter
        self.downloadCenter = downloadCenter
        actions = context.utilityActions
        guard let space = context.browser.shownSpace, !context.spaceAccess.isLocked(space),
            let badge = downloadCenter.badge(for: space.profileID)
        else {
            stacked = []
            listed = []
            assignment = nil
            return
        }
        assignment = BrowserSpaceRuntimeAssignment(space: space)
        stacked = badge.stackedIDs.compactMap(downloadCenter.row).filter { $0.download.finishedFileURL != nil }
        listed = badge.listedIDs.compactMap(downloadCenter.row)
    }

    // MARK: - Actions - Badge

    /// How many of `badge`'s new downloads the badge counts beside the pile:
    /// every one the pile doesn't show, a missing file among them.
    func unpiledCount(of badge: DownloadBadgeState) -> Int {
        guard !stacked.isEmpty else { return badge.displayedCount }
        return min(Self.maximumBadgeCount, max(0, badge.newCount - stacked.count))
    }

    // MARK: - Actions - Files

    /// Opens the file in the app the system gives it, and marks it seen.
    func openFile(_ file: DownloadState) {
        guard let assignment else { return }
        actions.openDownload(file.id, .open, assignment)
        acknowledge(file)
    }

    /// Marks the file seen, as it was handed on.
    func acknowledge(_ file: DownloadState) {
        downloadCenter.acknowledge(file.id)
    }

    /// What the hand does with `file` in the corner whose list `presentation`
    /// shows: a click opens it, and a file handed on is marked seen and hides
    /// the list.
    func hand(
        for file: DownloadState, presentation: BrowserSidebarLibraryFlyoutPresentation
    ) -> BrowserDownloadFilePickUp.Hand {
        BrowserDownloadFilePickUp.Hand(
            press: { presentation.press(file.id, isDown: $0) },
            open: {
                presentation.dismiss()
                openFile(file)
            },
            lift: { presentation.lift(file.id) },
            put: { isHandedOn in
                if isHandedOn { acknowledge(file) }
                presentation.put(file.id, isHandedOn: isHandedOn)
            })
    }
}
