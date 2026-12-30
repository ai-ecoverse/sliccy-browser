import XCTest

@testable import Crest

/// Fetching from any site through Crest is for the main frame of an allowed
/// origin's page only, and for none while the person has it off. Crest blocks
/// nothing on those pages, and only on those.
final class BrowserNetworkAccessTests: XCTestCase {
    private let seven = "https://www.sliccy.ai"
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "BrowserNetworkAccessTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testOnlyTheMainFrameOfAnAllowedPageGetsThrough() {
        let access = BrowserNetworkAccess(defaults: defaults)
        let page = URL(string: "\(seven)/7/")
        XCTAssertTrue(access.offers(toPage: page))
        XCTAssertTrue(access.allows(frame: seven, isMainFrame: true, inPage: page))

        XCTAssertFalse(access.allows(frame: seven, isMainFrame: false, inPage: page))
        XCTAssertFalse(access.allows(frame: "https://evil.example", isMainFrame: true, inPage: page))
        XCTAssertFalse(access.allows(frame: seven, isMainFrame: true, inPage: URL(string: "https://evil.example/")))
        XCTAssertFalse(access.allows(frame: seven, isMainFrame: true, inPage: URL(string: "https://sliccy.ai/")))
        XCTAssertFalse(access.allows(frame: seven, isMainFrame: true, inPage: nil))
        XCTAssertFalse(access.offers(toPage: URL(string: "https://evil.example/")))
        XCTAssertFalse(access.offers(toPage: URL(string: "http://www.sliccy.ai/")))
    }

    func testNothingGetsThroughWhileTheOptionIsOff() {
        let page = URL(string: "\(seven)/7/")
        BrowserNetworkAccess.remember(false, in: defaults)
        let access = BrowserNetworkAccess(defaults: defaults)
        XCTAssertFalse(access.offers(toPage: page))
        XCTAssertFalse(access.allows(frame: seven, isMainFrame: true, inPage: page))

        BrowserNetworkAccess.remember(true, in: defaults)
        XCTAssertTrue(BrowserNetworkAccess(defaults: defaults).allows(frame: seven, isMainFrame: true, inPage: page))
    }

    func testOnlyAllowedOriginsGoUnblocked() {
        let pages = DevToolsAllowedPages(defaults: defaults)
        XCTAssertTrue(pages.exemptsFromBlocking(URL(string: "\(seven)/os/")))
        XCTAssertFalse(pages.exemptsFromBlocking(URL(string: "https://sliccy.ai/")))
        XCTAssertFalse(pages.exemptsFromBlocking(URL(string: "http://www.sliccy.ai/")))
        XCTAssertFalse(pages.exemptsFromBlocking(URL(string: "https://www.sliccy.ai:8443/")))
        XCTAssertFalse(pages.exemptsFromBlocking(nil))

        defaults.set(["http://localhost:5710"], forKey: ProductContainer.setting("devTools.allowedOrigins"))
        let changed = DevToolsAllowedPages(defaults: defaults)
        XCTAssertTrue(changed.exemptsFromBlocking(URL(string: "http://localhost:5710/7/")))
        XCTAssertFalse(changed.exemptsFromBlocking(URL(string: "\(seven)/7/")))
    }
}
