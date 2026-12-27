import Foundation
import Observation

@Observable
@MainActor
final class MobileBrowserNavigationState {
    private(set) var presentation: MobileBrowserPresentation = .compact
    private var compactPagePresentationPhase: MobileCompactPagePresentationPhase
    private(set) var regularSidebarPresentation: BrowserSidebarPresentation {
        didSet { isRegularSidebarRevealedByPointer = false }
    }
    /// Whether a pointer resting at the window's edge brought a hidden sidebar
    /// out, until the pointer leaves it.
    private(set) var isRegularSidebarRevealedByPointer = false
    private(set) var compactToolbarIsHidden = false
    /// Whether scrolling the page put the bar away, which it gives back by
    /// itself where hiding the bar by hand lasts.
    private(set) var scrollingHidBar = false
    /// Whether the column beside the page of a phone on its side is away, and
    /// whether its tabs are open there. Standing the phone up clears both.
    var sideColumnIsAway = false
    var sideTabsAreOpen = false
    /// Whether the closed iPhone Duo's page toolbar is out over its page. A
    /// docked one shows whatever this says.
    private(set) var pageToolbarIsOut = false
    let utilityPresentation = BrowserUtilityPresentationState()
    /// How many links other apps have opened here. Each puts away what covers
    /// the page it opened, such as Settings.
    private(set) var outsideLinkCount = 0

    /// Whether a narrow window may float its sidebar over the page. When it
    /// may not, the full-screen tab viewer is its only sidebar, and the
    /// sidebar stays docked while the window is narrow.
    var allowsCompactFloatingSidebar: Bool {
        didSet {
            guard allowsCompactFloatingSidebar != oldValue, hasAdaptedPresentation else { return }
            dockIfFloatingIsNotAllowed()
        }
    }

    @ObservationIgnored
    private let transientSidebarDismissalDelay: Duration
    @ObservationIgnored
    private var transientSidebarDismissalTask: Task<Void, Never>?
    @ObservationIgnored
    private var transientSidebarDismissalIsPaused = false
    @ObservationIgnored
    private var lockedSpaceKeepsSidebarVisible = false
    /// The window has measured itself, so `presentation` is its own.
    @ObservationIgnored
    private var hasAdaptedPresentation = false
    /// Whether a narrow window docked a sidebar the person had hidden at
    /// regular width, which hides again once the window widens. The window's
    /// saved state never hears of it.
    @ObservationIgnored
    private(set) var dockedHiddenSidebarWhileNarrow = false
    /// Whether the window put its docked sidebar away because a fold divides
    /// a split's pages. It docks again once the fold no longer does, and the
    /// window's saved state never hears of it.
    private(set) var hidSidebarForFoldedSplit = false
    /// Whether a fold divides a split's pages now, which leaves no room for a
    /// docked sidebar beside them.
    private(set) var foldDividesSplit = false
    /// Where the wide window's editor keeps the sidebar for as long as it is
    /// open, docked or hidden, or nil while it is closed. The window never
    /// saves it.
    var sidebarWhileEditing: BrowserSidebarPresentation?
    /// The half of the window a fold offers the open tabs as cards, or nil. It
    /// stands over the sidebar the person chose, which the window goes on
    /// keeping, and saving, as it was.
    private(set) var cardsHalf: MobileCardsHalf?
    /// Whether the person put those cards away, which lasts until the fold no
    /// longer offers them a half.
    private(set) var cardsAreAway = false

    init(
        regularSidebarIsPresented: Bool = true,
        initiallyShowsCompactPage: Bool = false,
        allowsCompactFloatingSidebar: Bool = true,
        transientSidebarDismissalDelay: Duration = .seconds(5)
    ) {
        regularSidebarPresentation =
            regularSidebarIsPresented
            ? .docked
            : .collapsed
        self.allowsCompactFloatingSidebar = allowsCompactFloatingSidebar
        self.transientSidebarDismissalDelay = transientSidebarDismissalDelay
        compactPagePresentationPhase =
            initiallyShowsCompactPage
            ? .page
            : .tabViewer
    }

    var defersPageActivation: Bool {
        presentation.presentsPageOverTabViewer && !compactShowsPage
    }

    var compactShowsPage: Bool {
        compactPagePresentationPhase.showsPage
    }

    /// Whether a page's bar has shrunk out of the way, by hand or by
    /// scrolling.
    var compactBarIsAway: Bool { compactToolbarIsHidden || scrollingHidBar }

    var compactPageIsFullyPresented: Bool {
        compactPagePresentationPhase == .page
    }

    var compactTabViewerChromeIsVisible: Bool {
        compactPagePresentationPhase == .tabViewer
    }

    var regularSidebarIsPresented: Bool {
        visibleRegularSidebarPresentation.showsSidebar
    }

    /// Where the sidebar shows. One a pointer brought out floats over the
    /// page, while the window still keeps it, and saves it, as hidden. The
    /// window's editor docks or hides it either way, and so does a fold that gives the
    /// open tabs a half as cards, until the person puts those away.
    var visibleRegularSidebarPresentation: BrowserSidebarPresentation {
        if let sidebarWhileEditing { return sidebarWhileEditing }
        if cardsHalf != nil { return cardsAreAway ? .collapsed : .docked }
        return isRegularSidebarRevealedByPointer ? .floating : regularSidebarPresentation
    }

    var regularSidebarIsDocked: Bool {
        regularSidebarPresentation == .docked
    }

    /// Whether the sidebar shows docked now, whatever the window keeps.
    var regularSidebarStandsDocked: Bool {
        visibleRegularSidebarPresentation == .docked
    }

    /// Whether the open tabs stand under the page as cards now, with the
    /// window's controls in a row over them.
    var cardsStandBelowPage: Bool {
        cardsHalf?.standsBelowPage == true && !cardsAreAway
    }

    /// What the regular sidebar's button does now. Where a fold divides a
    /// split's pages there is no room beside them to dock in, and where it
    /// gives the open tabs a half there is nothing to dock.
    var regularSidebarToggleAction: BrowserSidebarToggleAction {
        guard foldDividesSplit || cardsHalf != nil else {
            return visibleRegularSidebarPresentation.sidebarToggleAction
        }
        return regularSidebarIsPresented ? .hide : .show
    }

    /// A narrow phone's full-screen tab viewer is its docked sidebar. Once the
    /// page is presented, the shared sidebar can only be floating or collapsed;
    /// a persisted regular-width dock state must not force the phone into the
    /// expanded shell.
    var compactSidebarPresentation: BrowserSidebarPresentation {
        guard compactShowsPage else { return .docked }
        return regularSidebarPresentation == .floating
            ? .floating
            : .collapsed
    }

    func selectTab() {
        presentation.selectTab(on: self)
    }

    /// Clears the way for a page another app opened here.
    func showOutsideLink() {
        outsideLinkCount += 1
    }

    /// Brings the page a row selection chose up over a narrow window's tab
    /// viewer.
    func presentPageFromTabViewer() {
        if compactPagePresentationPhase == .tabViewer {
            // The full-screen phone tab viewer is the docked sidebar. A
            // normal row selection must therefore enter the original
            // docked detail flow even if a prior window session last used
            // the floating sidebar. The Undock button takes the separate
            // toggleCompactSidebar path and keeps the floating mode.
            dockRegularSidebar()
        }
        restPageToolbars()
        compactPagePresentationPhase = .presentingPage
    }

    /// A regular window shows its page beside the sidebar. Once it narrows,
    /// that page stays on screen, over the tab viewer.
    func keepPageForNarrowWidth() {
        compactPagePresentationPhase = .page
    }

    /// Setup can finish before the new browser root has resolved its width.
    /// Retain the requested page even if the previous presentation was regular.
    func presentSelectedTabAfterSetup() {
        dockRegularSidebar()
        restPageToolbars()
        compactPagePresentationPhase = .presentingPage
    }

    /// The stable view state changes immediately while SwiftUI supplies only
    /// the visual morph between a page and its tab row. There is no modal
    /// dismissal phase to stall in.
    func showTabViewer() {
        restPageToolbars()
        compactPagePresentationPhase = .tabViewer
        presentation.placeSidebarForTabViewer(on: self)
    }

    /// A lock is a privacy-state change inside the selected Space, not a new
    /// navigation mode. Keep the sidebar presentation the user is already in:
    /// a docked phone returns to its full-screen tab viewer, while a floating
    /// or collapsed sidebar becomes a persistent floating lock surface over
    /// the existing window.
    func prepareForLockedSpace() {
        lockedSpaceKeepsSidebarVisible = true
        restPageToolbars()
        presentation.prepareForLockedSpace(on: self)
    }

    /// A narrow window keeps an undocked sidebar floating over the page it
    /// shows, and otherwise returns to its full-screen tab viewer.
    func keepLockedSpaceOverCompactPage() {
        if compactShowsPage, regularSidebarPresentation != .docked {
            cancelTransientSidebarDismissal()
            regularSidebarPresentation = .floating
        } else {
            showTabViewer()
        }
    }

    /// A regular window brings a hidden sidebar back, so the lock stays on
    /// screen, and brings back cards the person put away.
    func keepLockedSpaceBesidePage() {
        cancelTransientSidebarDismissal()
        bringCardsBack()
        if regularSidebarPresentation == .collapsed {
            regularSidebarPresentation = .revealed
        }
    }

    func finishLockedSpaceTransition() -> MobileBrowserSpaceSwitchDestination {
        lockedSpaceKeepsSidebarVisible = false
        return MobileBrowserSpaceSwitchDestination.afterLeavingLockedSpace(
            in: presentation,
            sidebarPresentation: regularSidebarPresentation
        )
    }

    func hideCompactToolbar() {
        guard presentation.presentsPageOverTabViewer, compactShowsPage else { return }
        compactToolbarIsHidden = true
    }

    func showCompactToolbar() {
        compactToolbarIsHidden = false
        scrollingHidBar = false
    }

    /// Puts the bar away for a page that scrolls, or brings it back. Only a
    /// page on show has a bar to lose, as when it is hidden by hand.
    func setScrollingHidBar(_ isHidden: Bool) {
        let isAway = isHidden && presentation.presentsPageOverTabViewer && compactShowsPage
        guard isAway != scrollingHidBar else { return }
        scrollingHidBar = isAway
    }

    func pullPageToolbarOut() {
        pageToolbarIsOut = true
    }

    func putPageToolbarAway() {
        pageToolbarIsOut = false
    }

    /// Puts a page's toolbars where they start: the bar at its bottom shown,
    /// and the closed display's tools away.
    private func restPageToolbars() {
        showCompactToolbar()
        pageToolbarIsOut = false
    }

    func completePagePresentation() {
        guard compactPagePresentationPhase == .presentingPage else { return }
        compactPagePresentationPhase = .page
    }

    /// Brings a hidden sidebar back where this device keeps a revealed one:
    /// floating over the page for a few seconds, or docked beside it. One a
    /// pointer already brought out stays the pointer's, so no timer closes it,
    /// and cards the person put away come back to their half instead.
    func showRegularSidebar() {
        guard cardsHalf == nil else { return bringCardsBack() }
        guard !isRegularSidebarRevealedByPointer else { return }
        regularSidebarPresentation = .revealed
        scheduleTransientSidebarDismissal()
    }

    func dockRegularSidebar() {
        cancelTransientSidebarDismissal()
        regularSidebarPresentation = .docked
    }

    func hideRegularSidebar() {
        cancelTransientSidebarDismissal()
        regularSidebarPresentation = .collapsed
    }

    func toggleRegularSidebar() {
        visibleRegularSidebarPresentation.toggle(on: MobileRegularSidebarToggle(navigation: self))
    }

    /// Floats a hidden sidebar over a regular window's page for a pointer, or
    /// puts it away with the list open in it. A sidebar shown any other way is
    /// left as it is.
    func setRegularSidebarRevealedByPointer(_ isRevealed: Bool) {
        guard isRevealed != isRegularSidebarRevealedByPointer,
            !isRevealed || (presentation == .regular && regularSidebarPresentation == .collapsed)
        else { return }
        isRegularSidebarRevealedByPointer = isRevealed
        if !isRevealed { utilityPresentation.dismiss() }
    }

    /// Uses the same three sidebar states as regular-width windows while
    /// adapting only what "docked" means on a narrow phone. Without a
    /// floating sidebar it moves between the tab viewer and the page.
    func toggleCompactSidebar() {
        compactSidebarPresentation.toggle(on: MobileCompactSidebarToggle(navigation: self))
    }

    /// Brings the page up over a narrow window's tab viewer, with its toolbar.
    func presentCompactPage() {
        restPageToolbars()
        compactPagePresentationPhase = .presentingPage
    }

    func handleRegularSidebarInteraction() {
        scheduleTransientSidebarDismissal()
    }

    func handleRegularPageInteraction() {
        setRegularSidebarRevealedByPointer(false)
        guard regularSidebarPresentation == .floating, cardsHalf == nil else { return }
        hideRegularSidebar()
    }

    func setTransientSidebarDismissalPaused(_ isPaused: Bool) {
        guard transientSidebarDismissalIsPaused != isPaused else { return }
        transientSidebarDismissalIsPaused = isPaused
        if isPaused {
            transientSidebarDismissalTask?.cancel()
            transientSidebarDismissalTask = nil
        } else {
            scheduleTransientSidebarDismissal()
        }
    }

    func adapt(to presentation: MobileBrowserPresentation) {
        if presentation.presentsPageOverTabViewer {
            setRegularSidebarRevealedByPointer(false)
            adaptToCardsHalf(nil)
            sidebarWhileEditing = nil
        }
        self.presentation = presentation
        hasAdaptedPresentation = true
        presentation.adapt(self)
        dockIfFloatingIsNotAllowed()
    }

    /// Puts a docked sidebar away while a fold divides a split's pages, so the
    /// pages take a side each and the sidebar floats over them when called,
    /// and docks it again when the fold no longer does.
    func adaptToFoldedSplit(_ splitsPagesAtFold: Bool) {
        foldDividesSplit = splitsPagesAtFold
        if splitsPagesAtFold {
            guard regularSidebarPresentation == .docked else { return }
            hidSidebarForFoldedSplit = true
            hideRegularSidebar()
        } else if hidSidebarForFoldedSplit {
            hidSidebarForFoldedSplit = false
            // The sidebar was docked before the fold put it away, so a narrow
            // window that docked it again meanwhile must not hide it on
            // widening.
            dockedHiddenSidebarWhileNarrow = false
            if regularSidebarPresentation != .docked {
                dockRegularSidebar()
            }
        }
    }

    /// Takes note of the half a fold offers the open tabs as cards, or that it
    /// offers none any more, which leaves the sidebar as the person had it. One
    /// that floated over the page then goes on counting down.
    func adaptToCardsHalf(_ half: MobileCardsHalf?) {
        guard half != cardsHalf else { return }
        cardsHalf = half
        guard half == nil else {
            setRegularSidebarRevealedByPointer(false)
            transientSidebarDismissalTask?.cancel()
            return
        }
        cardsAreAway = false
        scheduleTransientSidebarDismissal()
    }

    /// Puts the cards on their own half away, which gives the page the window.
    func putCardsAway() {
        cardsAreAway = cardsHalf != nil
    }

    func bringCardsBack() {
        if cardsAreAway { cardsAreAway = false }
    }

    /// A window that widens shows its toolbar, and hides again a sidebar it
    /// docked only because it was narrow.
    func leaveNarrowWidth() {
        restPageToolbars()
        if dockedHiddenSidebarWhileNarrow, regularSidebarPresentation == .docked {
            hideRegularSidebar()
        }
        dockedHiddenSidebarWhileNarrow = false
    }

    /// A narrow window that may not float its sidebar keeps it docked, which
    /// keeps the page full screen under the compact toolbar. A sidebar hidden
    /// at regular width hides again when the window widens.
    private func dockIfFloatingIsNotAllowed() {
        guard presentation.presentsPageOverTabViewer, !allowsCompactFloatingSidebar,
            regularSidebarPresentation != .docked
        else {
            return
        }
        dockedHiddenSidebarWhileNarrow = true
        dockRegularSidebar()
    }

    private func scheduleTransientSidebarDismissal() {
        guard cardsHalf == nil,
            regularSidebarPresentation == .floating,
            !transientSidebarDismissalIsPaused,
            !lockedSpaceKeepsSidebarVisible
        else { return }
        transientSidebarDismissalTask?.cancel()
        let delay = transientSidebarDismissalDelay
        transientSidebarDismissalTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.hideRegularSidebar()
        }
    }

    private func cancelTransientSidebarDismissal() {
        transientSidebarDismissalTask?.cancel()
        transientSidebarDismissalTask = nil
        transientSidebarDismissalIsPaused = false
    }
}
