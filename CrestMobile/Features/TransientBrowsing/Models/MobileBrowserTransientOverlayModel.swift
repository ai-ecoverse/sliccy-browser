import Foundation
import Observation
import UIKit

@Observable
@MainActor
final class MobileBrowserTransientOverlayModel {
    // MARK: - Variables

    let request: any MobileBrowserTransientRequest
    private(set) var pageLease: MobileBrowserTransientPageLease?
    private(set) var releasedPageSnapshot: BrowserTransientPageSnapshot?
    private(set) var wasPromoted = false

    /// What the card shows while it closes into its background tab, the live
    /// page having already moved there.
    private(set) var departingSnapshot: UIImage?

    /// The core page the released snapshot names, unloaded with its state
    /// kept so the core still knows what it showed until the snapshot goes.
    @ObservationIgnored private var unloadedPage: CorePage?
    @ObservationIgnored let browser: BrowserStore
    @ObservationIgnored let pages: MobileBrowserPageStore
    @ObservationIgnored let coordinator: BrowserTransientBrowsingCoordinator
    @ObservationIgnored let spaceAccess: BrowserSpaceAccessController
    @ObservationIgnored private let preferences: BrowserTransientBrowsingPreferences
    @ObservationIgnored private let activityClock: BrowserTransientActivityClock
    @ObservationIgnored private let didPromote: () -> Void
    /// Finds the icon the tab a Peek opened from shows for it, or nil for a
    /// Quick Window, which has no such tab.
    @ObservationIgnored private(set) lazy var iconFollower = request.makeIconFollower(for: self)

    /// The Space the overlay browses, as the read model holds it.
    var spaceModel: SpaceModel? {
        browser.spaceModel(matching: request.spaceAssignment)
    }

    var page: MobileBrowserPage? {
        pageLease?.page
    }

    var motionState: BrowserPeekMotionState? {
        request.motionState(in: coordinator)
    }

    var isSelected: Bool {
        request.isSelected(in: browser)
    }

    var hasSource: Bool {
        request.hasSource(in: browser)
    }

    /// The inactivity wait a Quick Window restarts when its activity or its
    /// lifetime changes.
    var archiveTimer: BrowserTransientArchiveTimer {
        BrowserTransientArchiveTimer(activity: activityClock.revision, lifetime: preferences.archiveLifetime)
    }

    var isClosingIntoBackgroundTab: Bool {
        wasPromoted && motionState?.returnsToSource == true
    }

    var isCurrentRequest: Bool {
        request.isPresented(by: coordinator)
    }

    private var sourceDisposition: BrowserTransientLeaseDisposition {
        disposition(ofSpaceMatching: request.spaceAssignment)
    }

    private var currentSnapshot: BrowserTransientPageSnapshot? {
        pageLease.map(snapshot) ?? releasedPageSnapshot
    }

    // MARK: - Initializers

    init(
        request: any MobileBrowserTransientRequest,
        browser: BrowserStore,
        pages: MobileBrowserPageStore,
        coordinator: BrowserTransientBrowsingCoordinator,
        spaceAccess: BrowserSpaceAccessController,
        preferences: BrowserTransientBrowsingPreferences,
        didPromote: @escaping () -> Void = {}
    ) {
        self.request = request
        self.browser = browser
        self.pages = pages
        self.coordinator = coordinator
        self.spaceAccess = spaceAccess
        self.preferences = preferences
        self.didPromote = didPromote
        activityClock = BrowserTransientActivityClock()
        browser.core.follow(Engines.PageRecords.self, owner: self) { [weak self] in self?.recordActivity(after: $0) }
        browser.core.follow(TransientPageClosed.self, owner: self) { [weak self] in self?.pageClosed($0) }
    }

    // MARK: - Actions - Page

    @discardableResult
    func preparePage(isActive: Bool) -> Bool {
        guard let space = sourceDisposition.settle(on: self) else { return false }
        if let pageLease, pageLease.isReusable(for: request.spaceAssignment) {
            pageLease.setActive(isActive && isSelected)
            return true
        }
        pageLease?.release()
        pageLease = request.makePageLease(for: self, from: pages, in: space)
        guard let pageLease else {
            dismissUnavailableRequest()
            return false
        }
        forgetReleasedSnapshot()
        pageLease.setActive(isActive && isSelected)
        return true
    }

    func setActive(_ isActive: Bool) {
        guard sourceDisposition.settle(on: self) != nil else { return }
        pageLease?.setActive(isActive && isSelected)
        guard isActive else { return }
        activityClock.recordActivity(restartsTimerImmediately: true)
    }

    func setSourceLocked(_ isLocked: Bool) {
        guard isLocked else { return }
        releaseLease()
    }

    func setSourceAvailable(_ isAvailable: Bool) {
        guard !isAvailable else { return }
        dismissUnavailableRequest()
    }

    /// The core closed this request's page: it closed itself, as a page
    /// another page opened may, or its engine closed it. The Peek or Quick
    /// Window goes with it, keeping nothing of it.
    private func pageClosed(_ closed: TransientPageClosed) {
        guard pageLease?.pageID == closed.pageID else { return }
        dismissUnavailableRequest()
    }

    /// A navigation the core recorded for this request's page is activity,
    /// which keeps a Quick Window from archiving itself while in use.
    private func recordActivity(after records: Engines.PageRecords) {
        guard isCurrentRequest, let page = pageLease?.page, records.recordedNavigation(of: page.corePage.id) else {
            return
        }
        activityClock.recordActivity(restartsTimerImmediately: true)
    }

    func recordUserActivity() {
        activityClock.recordActivity()
    }

    func restorePage() {
        activityClock.recordActivity(restartsTimerImmediately: true)
        guard isCurrentRequest else {
            releaseLease()
            return
        }
        guard let pageLease, disposition(ofSpaceMatching: pageLease.assignment).settle(on: self) != nil else {
            return
        }
        pageLease.restore()
    }

    // MARK: - Actions - Keeping the Page

    /// Keeps the page as a tab of `destinationAssignment`'s Space and shows it.
    @discardableResult
    func promote(to destinationAssignment: BrowserSpaceRuntimeAssignment) -> Bool {
        guard keepPage(in: destinationAssignment, shows: true) != nil else { return false }
        dismissCoordinatorRequest()
        didPromote()
        return true
    }

    /// Keeps the page as a tab of `destinationAssignment`'s Space behind the
    /// one on screen, so the person stays on the page they opened it from.
    @discardableResult
    func promoteInBackground(to destinationAssignment: BrowserSpaceRuntimeAssignment) -> Bool {
        guard keepPage(in: destinationAssignment, shows: false) != nil else { return false }
        dismissCoordinatorRequest()
        BrowserNoticeCenter.shared.post(.openedInBackgroundTab)
        return true
    }

    /// Keeps the page at the tap, so the tap is never lost, then closes the
    /// card into where `normalizedLandingCenter` places the new tab on
    /// screen, or lets it go where nothing does.
    func closeIntoBackgroundTab(
        _ destinationAssignment: BrowserSpaceRuntimeAssignment,
        normalizedLandingCenter: @escaping @MainActor (UUID) -> CGPoint?
    ) {
        guard let page else { return }
        // Drawn before the page moves, while the card still shows it.
        let snapshot = page.captureViewport()
        guard let promoted = keepPage(in: destinationAssignment, shows: false) else { return }
        BrowserNoticeCenter.shared.post(.openedInBackgroundTab)
        guard let tabID = promoted.tabID else {
            dismissCoordinatorRequest()
            return
        }
        departingSnapshot = snapshot
        Task { [weak self] in
            guard let self else { return }
            await request.close(intoLanding: { normalizedLandingCenter(tabID) }, on: self)
        }
    }

    /// Removes a card that has closed into its background tab, whose tab
    /// already holds the page.
    func finishClosingIntoBackgroundTab() {
        guard isClosingIntoBackgroundTab else { return }
        dismissCoordinatorRequest()
    }

    private func keepPage(
        in destinationAssignment: BrowserSpaceRuntimeAssignment, shows: Bool
    ) -> BrowserTransientPagePromotion.PromotedPage? {
        activityClock.recordActivity(restartsTimerImmediately: true)
        guard isCurrentRequest,
            !wasPromoted,
            let pageLease,
            let page = pageLease.page,
            let promoted = BrowserTransientPagePromotion(
                page: page.corePage,
                url: page.live.documentURL ?? request.url,
                destinationAssignment: destinationAssignment,
                shows: shows
            ).perform(
                in: browser,
                isLocked: spaceAccess.isLocked,
                adoptPage: { tabID, destination in
                    pages.adoptTransientPage(pageLease, as: tabID, in: destination)
                }
            )
        else { return nil }

        request.rememberKeeping(page, in: destinationAssignment, preferences: preferences)
        wasPromoted = true
        if promoted.outcome == .openedNewPage {
            pageLease.release()
            pages.select()
        }
        return promoted
    }

    // MARK: - Actions - Presentation

    func selectLockedSpace(_ assignment: BrowserSpaceRuntimeAssignment) {
        guard isCurrentRequest else { return }
        request.selectLockedSpace(assignment, on: self)
    }

    func dismiss() {
        dismissCoordinatorRequest()
    }

    /// The card is on its way out, and `dismiss` follows once it has gone.
    func beginDismissal() {
        request.turnBackIcon(in: coordinator)
    }

    func dismissUnavailableRequest() {
        guard isCurrentRequest else { return }
        pageLease?.release()
        pageLease = nil
        forgetReleasedSnapshot()
        request.dismiss(from: coordinator)
    }

    func handleDisappearance() {
        guard !wasPromoted else { return }
        request.disappear(from: self)
        pageLease = nil
        forgetReleasedSnapshot()
    }

    func autoArchiveAfterInactivity() async {
        guard request.isQuickWindow,
            isCurrentRequest,
            let lifetime = preferences.archiveLifetime,
            await activityClock.waitUntilInactive(for: lifetime)
        else { return }
        dismissCoordinatorRequest()
    }

    private func dismissCoordinatorRequest() {
        guard isCurrentRequest else { return }
        request.close(on: self)
    }

    func dismissDownloadOnlyNavigation() {
        guard isCurrentRequest else { return }
        forgetReleasedSnapshot()
        request.dismiss(from: coordinator)
    }

    /// Files a Quick Window's page in the archive. The core archives a page
    /// once, and never one kept as a tab.
    func archiveCurrentSnapshot() {
        guard let snapshot = currentSnapshot else { return }
        browser.archiveTransientPage(snapshot.pageID, matching: snapshot.assignment)
    }

    func changeSpace(
        of quickWindowRequest: BrowserQuickWindowRequest,
        to destinationAssignment: BrowserSpaceRuntimeAssignment
    ) {
        guard isCurrentRequest,
            destinationAssignment.spaceID != quickWindowRequest.spaceID,
            let destination = browser.spaceModel(matching: destinationAssignment),
            !spaceAccess.isLocked(destination)
        else { return }
        let pageURL = currentSnapshot?.url ?? quickWindowRequest.initialURL
        let currentURL = pageURL ?? quickWindowRequest.url
        // Moving a page, not an empty lookup, remembers the Space for its site.
        if let pageURL {
            preferences.rememberSpace(destinationAssignment.spaceID, for: pageURL)
        }
        pageLease?.release()
        pageLease = nil
        forgetReleasedSnapshot()
        coordinator.presentQuickWindow(
            quickWindowRequest.retargeted(
                to: currentURL,
                assignment: destinationAssignment
            )
        )
    }

    // MARK: - Actions - Lease

    /// Whether the page may be kept in the Space `assignment` names, and the
    /// Space of the read model its page opens in.
    private func disposition(
        ofSpaceMatching assignment: BrowserSpaceRuntimeAssignment
    ) -> BrowserTransientLeaseDisposition {
        BrowserTransientLeaseDisposition(
            isPresentingRequest: isCurrentRequest,
            space: hasSource ? browser.spaceModel(matching: assignment) : nil,
            isLocked: spaceAccess.isLocked
        )
    }

    /// Lets the page go; a Quick Window keeps what it shows: the snapshot it
    /// archives on dismissal, and the core's memory of the page, both until
    /// the snapshot goes.
    func releaseLease() {
        guard let pageLease else { return }
        request.release(pageLease, on: self)
        self.pageLease = nil
    }

    /// Unloads `lease`'s page, keeping its snapshot and the core's memory of it.
    func unload(_ lease: MobileBrowserTransientPageLease) {
        let retained = snapshot(lease)
        forgetReleasedSnapshot()
        releasedPageSnapshot = retained
        unloadedPage = lease.unload()
    }

    /// Drops the released page's snapshot, and releases its page for good so
    /// the core forgets what it showed too.
    private func forgetReleasedSnapshot() {
        releasedPageSnapshot = nil
        unloadedPage?.release(keepingState: false)
        unloadedPage = nil
    }

    private func snapshot(
        _ lease: MobileBrowserTransientPageLease
    ) -> BrowserTransientPageSnapshot {
        BrowserTransientPageSnapshot(
            assignment: lease.assignment,
            url: lease.recoverableURL,
            title: lease.page?.live.title,
            pageID: lease.pageID
        )
    }
}

extension MobileBrowserTransientOverlayModel: BrowserTransientLeaseHolder {}
