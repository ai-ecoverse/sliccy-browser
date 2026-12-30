import XCTest

@testable import Crest

/// The width a window opens its sidebar at, from the one it kept.
@MainActor
final class BrowserSidebarWidthTests: XCTestCase {
    func testAWindowOpensItsSidebarAsNarrowAsItsLayoutLetsAPersonDragIt() throws {
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [
                SpaceState.Seed(name: "Test", symbol: "circle", accent: .indigo, folders: [], tabs: [])
            ]))
        _ = try browser.core.send(AdoptDeviceLayout())
        let wide = try XCTUnwrap(makeModel(browser, keeping: 164).sidebarFloor)
        XCTAssertEqual(makeModel(browser, keeping: 164).sidebarWidth, wide)

        // With the address field in a bar the sidebar holds fewer buttons, so
        // it goes narrower, and opens as narrow as it was left.
        let revision = try XCTUnwrap(browser.core.state.deviceLayout?.revision)
        _ = try browser.core.send(ApplyLayoutPreset(preset: .topBar, expectedRevision: revision))
        let narrow = try XCTUnwrap(makeModel(browser, keeping: 164).sidebarFloor)
        XCTAssertLessThan(narrow, wide)
        XCTAssertEqual(makeModel(browser, keeping: narrow).sidebarWidth, narrow)
        XCTAssertEqual(makeModel(browser, keeping: wide + 20).sidebarWidth, wide + 20)
    }

    private func makeModel(_ browser: BrowserStore, keeping width: CGFloat) -> BrowserRootModel {
        BrowserRootModel(
            browser: browser,
            pages: BrowserPagePool(browser: browser),
            chrome: BrowserChromeState(),
            spaceAccess: BrowserSpaceAccessController(),
            windowState: nil, startupBehavior: .lastActiveTab,
            persistedSidebarWidth: width
        )
    }
}
