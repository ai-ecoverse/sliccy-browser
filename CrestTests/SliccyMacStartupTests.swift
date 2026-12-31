#if SLICCY
    import XCTest

    @testable import Crest

    @MainActor
    final class SliccyMacStartupTests: XCTestCase {
        func testOnlyANewInstallIsSetToStartOnTheLastTab() {
            let browser = BrowserStore.hostingPages()
            let launch = BrowserLaunchEnvironment(values: [:], isXCTestRuntime: false)
            XCTAssertNil(browser.workspaceModel?.appPreferences)
            browser.startOnLastTabWhenNew(in: launch)
            XCTAssertEqual(browser.workspaceModel?.appPreferences?.startup, .lastActiveTab)

            let chooses = ChooseStartupBehavior(workspaceID: browser.family.workspaceID, behavior: .showStartPage)
            XCTAssertTrue(browser.sendAppPreferences(chooses))
            browser.startOnLastTabWhenNew(in: launch)
            XCTAssertEqual(browser.workspaceModel?.appPreferences?.startup, .showStartPage)
        }
    }
#endif
