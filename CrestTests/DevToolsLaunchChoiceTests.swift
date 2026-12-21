import XCTest

@testable import Crest

/// The DevTools port's launch choice: it opens until the person turns it off,
/// and each choice lasts across launches.
final class DevToolsLaunchChoiceTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "DevToolsLaunchChoiceTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testPortOpensAtLaunchUntilTurnedOff() {
        XCTAssertTrue(DevToolsLaunchChoice(defaults: defaults).opensAtLaunch)

        DevToolsLaunchChoice(defaults: defaults).remember(false)
        XCTAssertFalse(DevToolsLaunchChoice(defaults: defaults).opensAtLaunch)

        DevToolsLaunchChoice(defaults: defaults).remember(true)
        XCTAssertTrue(DevToolsLaunchChoice(defaults: defaults).opensAtLaunch)
    }

    func testLauncherLinkChoiceIsKeptApartFromThePort() {
        let link = DevToolsLaunchChoice(key: DevToolsLaunchChoice.launcherLinkKey, defaults: defaults)
        XCTAssertTrue(link.opensAtLaunch)

        link.remember(false)
        XCTAssertFalse(link.opensAtLaunch)
        XCTAssertTrue(DevToolsLaunchChoice(defaults: defaults).opensAtLaunch)
    }
}
