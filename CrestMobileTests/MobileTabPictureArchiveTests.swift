import Foundation
import XCTest

@testable import CrestMobile

@MainActor
final class MobileTabPictureArchiveTests: XCTestCase {
    /// A picture of a page is a file only while its tab is open in a standard
    /// Space nobody has to authenticate for, and the tab list draws pictures:
    /// a saved tab and a private one never get a file, and an open tab's goes
    /// once the tab closes, its Space is protected or the list draws rows.
    func testAPictureIsAFileOnlyWhileItsTabIsOpenInAnUnprotectedStandardSpace() async throws {
        let closing = openTab("Closing")
        let staying = openTab("Staying")
        let saved = TabState.Seed(title: "Saved", url: URL(string: "https://saved.example"), placement: .saved)
        let guarded = openTab("Guarded")
        let home = space("Home", tabs: [closing, staying, saved])
        let study = space("Study", tabs: [guarded])
        let browser = BrowserStore.hostingPages(SessionState.Seed(spaces: [home, study]), showing: home.id)
        let look = Look()
        let kept = try makeArchive(over: browser, look: look)
        for tab in [closing, staying, saved, guarded] { kept.take(of: tab.id) }
        await kept.archive.settle()
        XCTAssertEqual(try kept.tabIDs(), [closing.id, staying.id, guarded.id])

        XCTAssertTrue(browser.closeTab(closing.id, in: home.id))
        XCTAssertNil(browser.updateSpaceAccessPolicy(.deviceOwnerAuthentication, in: study.id))
        await kept.archive.settle()
        kept.take(of: closing.id)
        kept.take(of: guarded.id)
        await kept.archive.settle()
        XCTAssertEqual(try kept.tabIDs(), [staying.id])

        look.showsPictures = false
        await kept.archive.settle()
        XCTAssertEqual(try kept.tabIDs(), [])

        let secret = openTab("Secret")
        let privateBrowser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [space("Private", tabs: [secret])]), workspaceKind: .private)
        let privately = try makeArchive(over: privateBrowser, look: Look())
        privately.take(of: secret.id)
        await privately.archive.settle()
        XCTAssertEqual(try privately.tabIDs(), [])
    }

    /// Clearing what sites kept lets go of a page's picture, and none is taken
    /// of the page while it still shows what it did: only once it loads anew.
    func testAClearedPageIsHeldBackUntilItLoadsAnew() async throws {
        let tab = TabState.Seed(title: "Shown", url: URL(string: "about:blank"), placement: .current)
        let home = space("Home", tabs: [tab])
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [home]), showing: home.id, tabs: [home.id: tab.id])
        let pages = MobileBrowserPageStore(browser: browser, usesEphemeralWebsiteDataStores: true)
        pages.select()
        let page = try XCTUnwrap(pages.activePage)
        try await waitUntil { !page.live.isLoading }
        XCTAssertFalse(pages.tabPictures.holdsBack(tab.id))

        pages.tabPictures.forget([tab.id])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(pages.tabPictures.holdsBack(tab.id))

        page.webView.loadHTMLString("<p>Signed out</p>", baseURL: URL(string: "https://shown.example"))
        try await waitUntil { !pages.tabPictures.holdsBack(tab.id) }
    }

    // MARK: - Fixtures

    /// Whether the device's tab list draws pictures.
    @MainActor
    private final class Look {
        var showsPictures = true
    }

    /// An archive that keeps its files in a folder of its own, and a window
    /// that hands it pictures.
    @MainActor
    private struct Kept {
        let archive: MobileTabPictureArchive
        let pages: MobileBrowserPageStore
        let folder: URL

        func take(of tabID: UUID) {
            archive.save(
                BrowserTabPicture(data: Data("picture".utf8), aspectRatio: 1, takenAt: .now), of: tabID,
                from: pages.tabPictures)
        }

        func tabIDs() throws -> Set<UUID> {
            guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            return Set(files.compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) })
        }
    }

    private func makeArchive(over browser: BrowserStore, look: Look) throws -> Kept {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let archive = MobileTabPictureArchive(browser: browser, files: MobileTabPictureFiles(folder: folder)) {
            look.showsPictures
        }
        return Kept(
            archive: archive, pages: MobileBrowserPageStore(browser: browser, usesEphemeralWebsiteDataStores: true),
            folder: folder)
    }

    private func openTab(_ title: String) -> TabState.Seed {
        TabState.Seed(title: title, url: URL(string: "https://\(title.lowercased()).example"), placement: .current)
    }

    private func space(_ name: String, tabs: [TabState.Seed]) -> SpaceState.Seed {
        SpaceState.Seed(
            id: UUID(), profileID: UUID(), name: name, symbol: "circle", accent: .indigo, folders: [], tabs: tabs)
    }
}
