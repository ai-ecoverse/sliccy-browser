import SwiftUI
import UIKit

/// Does in a window of an iPhone or iPad what the core asks of it. What the
/// app does while it has no window in front, `MobileApplicationActionPerformer`
/// says instead.
@MainActor
class MobileActionPerformer: ApplePlatformActionPerformer {
    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    /// The window's views, whose own state holds its palette, its lists and
    /// the address field, while they are on screen.
    private var content: MobileBrowserRootContent?
    /// Where the button that asked lies in the window, which a sheet it opens
    /// points at.
    private var origin: CGRect?
    /// Whether what the core asked last already shows what the window goes to,
    /// so nothing brings the shown tab forward over it.
    private var presentedItself = false

    // MARK: - Initializers

    init(browser: BrowserStore, pages: MobileBrowserPageStore) {
        self.browser = browser
        self.pages = pages
    }

    // MARK: - Actions - Answering

    /// Works in the window `content` draws from now on.
    func work(in content: MobileBrowserRootContent) {
        self.content = content
    }

    /// Lets go of the window's views once they are gone.
    func leave() {
        content = nil
    }

    /// Runs `command`, whose requests open from `origin`, in the window
    /// `content` draws, and answers whether one of them showed what the window
    /// goes to itself.
    func answering(in content: MobileBrowserRootContent, from origin: CGRect?, _ command: () -> Void) -> Bool {
        work(in: content)
        self.origin = origin
        presentedItself = false
        defer { self.origin = nil }
        command()
        return presentedItself
    }

    // MARK: - Actions - Lookup

    func page(_ id: UUID) -> MobileBrowserPage? {
        pages.host.livePages.first { $0.corePage.id == id }
    }

    // MARK: - Actions - Windows

    func openNormalWindow(_ value: OpenNormalWindow) {
        content?.openWindow(value: MobileWindowRequest())
    }

    /// Opens the address as a new tab in the Space, unlocking it first, since
    /// Quick Windows are the Mac's.
    func openQuickWindow(_ value: OpenQuickWindow) {
        guard let spaceID = value.spaceID, let url = value.initialURL.flatMap(URL.init(string:)) else { return }
        content?.model.openPage(url, inSpace: spaceID)
    }

    /// Takes the window into private browsing and back, or opens the page
    /// there.
    func openPrivateWindow(_ value: OpenPrivateWindow) {
        if let url = value.initialURL.flatMap(URL.init(string:)) {
            guard ExternalWebLink.accepts(url) else { return }
            content?.openInPrivateBrowsing?(url)
        } else {
            content?.togglePrivateBrowsing()
        }
    }

    func closePrivateBrowsing(_ value: ClosePrivateBrowsing) {
        content?.closePrivateBrowsing()
    }

    func closeHostWindow(_ value: CloseHostWindow) {
        guard let session = content?.windowAnchor?.window?.windowScene?.session else { return }
        UIApplication.shared.requestSceneSessionDestruction(session, options: nil)
    }

    // MARK: - Actions - Palette

    func openNewTabPalette(_ value: OpenNewTabPalette) {
        presentedItself = true
        content?.beginNewTab()
    }

    func openLocationPalette(_ value: OpenLocationPalette) {
        presentedItself = true
        content?.openLocation()
    }

    func dismissPalette(_ value: DismissPalette) {
        content?.dismissCommandPalette()
    }

    /// Opens the documents the person picks in Files as tabs in the Space on
    /// screen.
    func openLocalFile(_ value: OpenLocalFile) {
        guard let space = browser.shownSpace else { return }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let picker = MobileLocalFilePickerController(
            contentTypes: BrowserPageArchiveFormat.registered.openableContentTypes
        ) { [weak self] urls in self?.openLocalDocuments(urls, in: assignment) }
        pages.dialogPresenter.present(picker, from: origin, fallback: {})
    }

    private func openLocalDocuments(_ urls: [URL], in assignment: BrowserSpaceRuntimeAssignment) {
        let opened = urls.filter { url in
            ExternalLocalDocument.accepts(url) && browser.openNewTab(url: url, matching: assignment) != nil
        }
        guard !opened.isEmpty else { return }
        content?.model.activateSelectedTab()
    }

    // MARK: - Actions - In front of the tab

    /// Closes the Quick Window over the page, or else the shown tab's Peek.
    func closePeek(_ value: ClosePeek) {
        guard let transientBrowsing = content?.transientBrowsing else { return }
        if transientBrowsing.quickWindowRequest != nil {
            transientBrowsing.dismissQuickWindow()
        } else if let peek = transientBrowsing.peekRequests.last(where: { $0.isSelected(in: browser) }) {
            transientBrowsing.dismissPeek(peek)
        }
    }

    // MARK: - Actions - Chrome

    func toggleSidebar(_ value: ToggleSidebar) {
        content?.toggleSidebar()
    }

    func toggleLibrary(_ value: ToggleLibrary) {
        content?.toggleList(.library)
    }

    func toggleUtility(_ value: ToggleUtility) {
        guard let surface = BrowserUtilitySurface.of(value.surface) else { return }
        content?.toggleList(surface)
    }

    func presentUtility(_ value: PresentUtility) {
        guard let content, let surface = BrowserUtilitySurface.of(value.surface) else { return }
        content.presentation.presentList(surface, in: content)
    }

    func hideCompactToolbar(_ value: HideCompactToolbar) {
        content?.navigation.hideCompactToolbar()
    }

    func openSettings(_ value: OpenSettings) {
        presentedItself = true
        content?.model.openSettings()
    }

    // MARK: - Actions - Library

    func showRestoredTab(_ value: ShowRestoredTab) {
        guard browser.selectedSpaceID == value.spaceID else { return }
        content?.selectTab(value.tabID)
    }

    func openDownload(_ id: UUID, in destination: DownloadDestination) {
        pages.openDownload(id, in: destination)
    }

    // MARK: - Actions - Page

    /// Shows the tab again, whose page comes back at where it was.
    func reloadHostTab(_ value: ReloadHostTab) {
        guard browser.shownTab?.id == value.tabID, browser.selectedSpaceID == value.spaceID else { return }
        content?.model.activateSelectedTab()
    }

    /// Sends the pinned or saved tab back to the address it was saved at,
    /// showing it.
    func returnHostTabToSavedAddress(_ value: ReturnHostTabToSavedAddress) {
        guard let content, let space = browser.spaceModel(value.spaceID) else { return }
        let spaceAccess = content.spaceAccess
        BrowserSavedLocationRestoreAction(
            browser: browser, pages: pages, spaceAccess: spaceAccess,
            show: { [browser, pages] shown in
                content.selectTab(shown.tabID)
                return MobileSelectedPageActionPort(
                    browser: browser, pages: pages, spaceAccess: spaceAccess, expectedAssignment: shown
                ).activePage
            }
        ).perform(BrowserTabRuntimeAssignment(tabID: value.tabID, in: BrowserSpaceRuntimeAssignment(space: space)))
    }

    func presentFindInPage(_ value: PresentFindInPage) {
        value.pageID.flatMap { page($0) }?.presentFind()
    }

    func findNextInPage(_ value: FindNextInPage) {
        value.pageID.flatMap { page($0) }?.findAgain(.forward)
    }

    func findPreviousInPage(_ value: FindPreviousInPage) {
        value.pageID.flatMap { page($0) }?.findAgain(.backward)
    }

    func toggleTranslationToolbar(_ value: ToggleTranslationToolbar) {
        guard let page = content?.model.selectedPage, !page.readerModeState.isActive else { return }
        page.translation.toggleToolbarVisibility()
    }

    func exportPageAsPdf(_ value: ExportPageAsPdf) {
        page(value.pageID)?.exportPDF(to: .files)
    }

    func savePageAsWebArchive(_ value: SavePageAsWebArchive) {
        page(value.pageID)?.exportWebArchive(to: .files)
    }

    func printHostPage(_ value: PrintHostPage) {
        page(value.pageID)?.printPage()
    }

    func shareHostPage(_ value: ShareHostPage) {
        page(value.pageID)?.sharePage(from: origin)
    }

    func addPageToHomeScreen(_ value: AddPageToHomeScreen) {
        page(value.pageID)?.addToHomeScreen(from: origin)
    }

    // MARK: - Actions - Site Controls

    func presentSiteControls(_ value: PresentSiteControls) {
        showSiteControls(nil, of: value.pageID)
    }

    func showPageQrCode(_ value: ShowPageQrCode) {
        showSiteControls(.qrCode, of: value.pageID)
    }

    private func showSiteControls(_ destination: SiteControlsPage?, of pageID: UUID) {
        guard let page = page(pageID) else { return }
        content?.presentedSiteControls = MobileSiteControlsRequest(page: page, destination: destination)
    }

    // MARK: - Actions - Clipboard and notices

    func copyPlainText(_ value: CopyPlainText) {
        UIPasteboard.general.string = value.text
        show(.copied)
    }

    func show(_ notice: BrowserNotice) {
        pages.notices.show(notice)
    }
}

// MARK: - Actions - Never asked of an iPhone or iPad

// The Mac has these.
extension MobileActionPerformer {
    func closeSidebarSelection(_ value: CloseSidebarSelection) { neverAsked(value) }
    func openBlankWindow(_ value: OpenBlankWindow) { neverAsked(value) }
    func openNextExtension(_ value: OpenNextExtension) { neverAsked(value) }
    func presentExtensions(_ value: PresentExtensions) { neverAsked(value) }
    func presentLayoutEditor(_ value: PresentLayoutEditor) { neverAsked(value) }
    func showSpaceForShortcut(_ value: ShowSpaceForShortcut) { neverAsked(value) }
    func showWebInspector(_ value: ShowWebInspector) { neverAsked(value) }
    func toggleDeveloperToolbar(_ value: ToggleDeveloperToolbar) { neverAsked(value) }
    func togglePageCapture(_ value: TogglePageCapture) { neverAsked(value) }
    func togglePageOnly(_ value: TogglePageOnly) { neverAsked(value) }
}
