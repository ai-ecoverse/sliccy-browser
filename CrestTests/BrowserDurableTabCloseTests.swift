import XCTest

@testable import Crest

@MainActor
final class BrowserDurableTabCloseTests: XCTestCase {
    /// Close Tab pressed with the palette open puts only the palette away, as
    /// Escape does; picked in the palette, it closes the shown tab.
    func testCloseTabWithPaletteOpenClosesOnlyThePalette() throws {
        let address = try XCTUnwrap(URL(string: "https://example.com"))
        let shown = TabState.Seed(title: "Shown", url: address, placement: .current)
        let other = TabState.Seed(title: "Other", url: address, placement: .current)
        let space = SpaceState.Seed(
            name: "Shown", symbol: "circle", accent: .indigo, folders: [], tabs: [shown, other])
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: shown.id])
        let chrome = BrowserChromeState()
        let actions = BrowserCommandActions(
            browser: browser, pages: BrowserPagePool(browser: browser), chrome: chrome, windows: nil)
        chrome.presentCommandPalette()

        actions.perform(.closeTabOrWindow)

        XCTAssertFalse(chrome.isCommandPalettePresented)
        XCTAssertTrue(try XCTUnwrap(browser.spaceModel(space.id)).tabs.contains(shown.id))

        chrome.presentCommandPalette()
        actions.paletteRegistry(shortcuts: nil).perform(.closeTabOrWindow)

        let closed = try XCTUnwrap(browser.spaceModel(space.id))
        XCTAssertFalse(closed.tabs.contains(shown.id))
        XCTAssertTrue(closed.archive.contains(tabID: shown.id))
    }

    /// Clear Other Tabs keeps the shown tab open and Clear All Tabs takes it too.
    func testOnlyClearAllTabsTakesTheShownTab() throws {
        let context = try makeContext(placement: .current)
        let browser = context.browser
        let actions = BrowserCommandActions(
            browser: browser, pages: BrowserPagePool(browser: browser), chrome: BrowserChromeState(), windows: nil)

        actions.perform(.clearOtherTabs)

        let space = try XCTUnwrap(browser.shownSpace)
        XCTAssertTrue(space.tabs.contains(context.tab.id))
        XCTAssertTrue(space.archive.contains(tabID: context.copy.id))

        actions.perform(.clearAllTabs)

        XCTAssertTrue(try XCTUnwrap(browser.shownSpace).archive.contains(tabID: context.tab.id))
    }

    private func makeContext(placement: TabPlacement) throws -> Context {
        let root = try XCTUnwrap(URL(string: "https://example.com/root"))
        let child = try XCTUnwrap(URL(string: "https://example.com/child"))
        let tab = TabState.Seed(title: "Durable", url: child, savedURL: root, placement: placement)
        let copy = TabState.Seed(title: "Independent copy", url: child, placement: .current)
        let space = SpaceState.Seed(
            name: "Test", symbol: "circle", accent: .indigo,
            folders: [], tabs: [tab, copy]
        )
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [space]),
            showing: space.id, tabs: [space.id: tab.id]
        )
        return Context(browser: browser, tab: tab, copy: copy)
    }

    private struct Context {
        let browser: BrowserStore
        let tab: TabState.Seed
        let copy: TabState.Seed
    }
}
