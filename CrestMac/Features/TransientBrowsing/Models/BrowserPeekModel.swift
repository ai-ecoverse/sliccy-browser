import AppKit
import Observation

@Observable
@MainActor
final class BrowserPeekModel {
    // MARK: - Variables

    let request: BrowserPeekRequest
    private(set) var pageLease: BrowserTransientPageLease?
    private(set) var wasPromoted = false
    /// What the card shows while it closes into its background tab, the live
    /// page having already moved there.
    private(set) var departingSnapshot: NSImage?
    /// The page a background tab already holds, which the card shows until
    /// its picture is in, so the card never blanks in between.
    private(set) var departingPage: BrowserPage?
    @ObservationIgnored let browser: BrowserStore
    @ObservationIgnored let pages: BrowserPagePool?
    @ObservationIgnored let spaceAccess: BrowserSpaceAccessController
    @ObservationIgnored private let coordinator: BrowserTransientBrowsingCoordinator
    /// Finds the icon the tab the Peek opened from shows for it.
    @ObservationIgnored private(set) lazy var iconFollower = BrowserPeekIconFollower(
        request: request, browser: browser, coordinator: coordinator, page: { [weak self] in self?.page?.corePage })

    /// The Space the Peek browses, as the read model holds it.
    var spaceModel: SpaceModel? {
        browser.spaceModel(matching: request.assignment)
    }

    var page: BrowserPage? {
        pageLease?.page
    }

    var motionState: BrowserPeekMotionState? {
        coordinator.motionState(for: request)
    }

    var isPullStaged: Bool {
        motionState != nil && coordinator.presentationPhase(for: request) == .staged
    }

    var isClosingIntoBackgroundTab: Bool {
        wasPromoted && motionState?.returnsToSource == true
    }

    var isSelected: Bool { request.isSelected(in: browser) }

    private var isCurrentRequest: Bool {
        coordinator.isPresentingPeek(request)
    }

    private var sourceDisposition: BrowserTransientLeaseDisposition {
        disposition(ofSpaceMatching: request.assignment)
    }

    // MARK: - Initializers

    init(
        request: BrowserPeekRequest,
        browser: BrowserStore,
        pages: BrowserPagePool,
        spaceAccess: BrowserSpaceAccessController,
        coordinator: BrowserTransientBrowsingCoordinator
    ) {
        self.request = request
        self.browser = browser
        self.pages = pages
        self.spaceAccess = spaceAccess
        self.coordinator = coordinator
        browser.core.follow(TransientPageClosed.self, owner: self) { [weak self] in self?.pageClosed($0) }
    }

    init(
        previewing request: BrowserPeekRequest,
        browser: BrowserStore,
        spaceAccess: BrowserSpaceAccessController,
        coordinator: BrowserTransientBrowsingCoordinator
    ) {
        self.request = request
        self.browser = browser
        pages = nil
        self.spaceAccess = spaceAccess
        self.coordinator = coordinator
    }

    // MARK: - Actions - Pull and Close

    /// Removes a card that has landed: back in its link (a pull let go short
    /// of opening, or a Peek closing), or in its background tab's row, whose
    /// tab already holds the page.
    func finishReturningPull() {
        guard motionState?.returnsToSource == true else { return }
        if !wasPromoted { releaseLease() }
        coordinator.dismissPeek(request)
    }

    /// Closes the Peek back into the link it grew out of, handing focus back
    /// at once; `finishReturningPull` removes it once the card has landed.
    /// False when the card is not shown.
    func closeIntoSource() -> Bool {
        returnFocus()
        return coordinator.closePeekIntoSource(request)
    }

    // MARK: - Actions - Page

    @discardableResult
    func preparePage(isActive: Bool) -> Bool {
        guard let space = sourceDisposition.settle(on: self) else { return false }
        if let pageLease, pageLease.isReusable(for: request.assignment) {
            pageLease.setActive(isActive && isSelected)
            return true
        }
        pageLease?.release()
        guard let pages else { return true }
        pageLease = pages.makePeekPageLease(
            request: request,
            in: space,
            onDownloadOnlyNavigation: { [weak coordinator, request = self.request] in
                coordinator?.dismissPeek(request)
            }
        )
        guard let pageLease else {
            dismissUnavailableRequest()
            return false
        }
        pageLease.setActive(isActive && isSelected)
        return true
    }

    func restorePage() {
        guard isCurrentRequest else {
            releaseLease()
            return
        }
        guard let pageLease, disposition(ofSpaceMatching: pageLease.assignment).settle(on: self) != nil else {
            return
        }
        pageLease.restore()
    }

    func setActive(_ isActive: Bool) {
        guard sourceDisposition.space != nil else {
            // Release inaccessible content without changing the window's presentation.
            releaseLease()
            return
        }
        pageLease?.setActive(isActive && isSelected)
    }

    func setSourceLocked(_ isLocked: Bool) {
        guard isLocked else { return }
        releaseLease()
    }

    func setSourceAvailable(_ isAvailable: Bool) {
        guard !isAvailable else { return }
        dismissUnavailableRequest()
    }

    func releaseForDisappearance() {
        guard !wasPromoted else { return }
        if isCurrentRequest {
            pageLease?.setActive(false)
        } else {
            releaseLease()
        }
    }

    /// The core closed the Peek's page: it closed itself, as a page another
    /// page opened may, or its engine closed it. The Peek goes with it.
    private func pageClosed(_ closed: TransientPageClosed) {
        guard pageLease?.pageID == closed.pageID else { return }
        dismissUnavailableRequest()
    }

    // MARK: - Actions - Keeping the Page

    @discardableResult
    func promote(to destinationAssignment: BrowserSpaceRuntimeAssignment) -> Bool {
        guard keepPage(in: destinationAssignment, shows: true) != nil else { return false }
        coordinator.dismissPeek(request)
        return true
    }

    @discardableResult
    func promoteInBackground(to destinationAssignment: BrowserSpaceRuntimeAssignment) -> Bool {
        guard keepPage(in: destinationAssignment, shows: false) != nil else { return false }
        coordinator.dismissPeek(request)
        browser.interactionObserver?.browserDidOpenBackgroundTab()
        return true
    }

    /// Keeps the page at the click, so the click is never lost.
    func closeIntoBackgroundTab(
        _ destinationAssignment: BrowserSpaceRuntimeAssignment,
        normalizedRowCenter: @escaping @MainActor (UUID) -> CGPoint?
    ) {
        guard let page else { return }
        var snapshotAnswer: NSImage??
        var isKept = false
        var keptTabID: UUID?
        // An engine that refuses the snapshot answers at once, before the
        // page is kept, so whichever of the two comes second closes the card.
        let closeOnceBothAreIn: @MainActor () -> Void = { [weak self] in
            guard let self, let snapshotAnswer, isKept, isCurrentRequest else { return }
            guard let snapshot = snapshotAnswer, let keptTabID else {
                coordinator.dismissPeek(request)
                return
            }
            departingSnapshot = snapshot
            departingPage = nil
            Task { [coordinator, request] in
                await coordinator.closePeek(request, intoLanding: { normalizedRowCenter(keptTabID) })
            }
        }
        // Asked for before the page moves, so it pictures the page as shown.
        page.captureViewport { snapshot in
            snapshotAnswer = .some(snapshot)
            closeOnceBothAreIn()
        }
        departingPage = page
        guard let promoted = keepPage(in: destinationAssignment, shows: false) else {
            departingPage = nil
            return
        }
        pages?.returnFocus(fromPeek: page)
        browser.interactionObserver?.browserDidOpenBackgroundTab()
        // Another Space loads the page anew and this one is released, which
        // leaves the card nothing to show while it waits for its picture.
        guard promoted.outcome == .adoptedLivePage else {
            departingPage = nil
            coordinator.dismissPeek(request)
            return
        }
        isKept = true
        keptTabID = promoted.tabID
        closeOnceBothAreIn()
    }

    /// By the core's rule for the same click on a link.
    func opensInBackground(_ click: LinkGesture) -> Bool {
        pageLease?.page?.corePage.selectsOpenedWindow(gesture: click) == false
    }

    private func keepPage(
        in destinationAssignment: BrowserSpaceRuntimeAssignment, shows: Bool
    ) -> BrowserTransientPagePromotion.PromotedPage? {
        guard let pages,
            isCurrentRequest,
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

        wasPromoted = true
        if promoted.outcome == .openedNewPage {
            pageLease.release()
        }
        pages.select()
        return promoted
    }

    // MARK: - Actions - Presentation

    func dismiss() {
        returnFocus()
        coordinator.dismissPeek(request)
    }

    func dismissUnavailableRequest() {
        returnFocus()
        releaseLease()
        coordinator.dismissPeek(request)
    }

    func selectLockedSpace(_ assignment: BrowserSpaceRuntimeAssignment) {
        guard let candidate = browser.spaceModel(matching: assignment),
            !spaceAccess.isLocked(candidate),
            coordinator.dismissPeek(request)
        else { return }
        browser.selectSpace(assignment.spaceID)
    }

    /// Gives the keyboard back to the tab under the Peek when the Peek's page
    /// holds it as the Peek closes.
    private func returnFocus() {
        guard let page else { return }
        pages?.returnFocus(fromPeek: page)
    }

    // MARK: - Actions - Lease

    /// Whether the page may be kept in the Space `assignment` names, and the
    /// Space of the read model its page opens in.
    private func disposition(
        ofSpaceMatching assignment: BrowserSpaceRuntimeAssignment
    ) -> BrowserTransientLeaseDisposition {
        BrowserTransientLeaseDisposition(
            isPresentingRequest: isCurrentRequest,
            space: request.hasSource(in: browser) ? browser.spaceModel(matching: assignment) : nil,
            isLocked: spaceAccess.isLocked
        )
    }

    func releaseLease() {
        pageLease?.release()
        pageLease = nil
    }
}

extension BrowserPeekModel: BrowserTransientLeaseHolder {}
