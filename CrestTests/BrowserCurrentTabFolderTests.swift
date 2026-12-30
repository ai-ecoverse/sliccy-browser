import Foundation
import XCTest

@testable import Crest

@MainActor
final class BrowserCurrentTabFolderTests: XCTestCase {

    func testSyncPreferencesIncludeEachFolderWithItsSectionAndPreserveDisabledLocalSections() async throws {
        let browser = makeBrowser()
        let space = try XCTUnwrap(browser.shownSpace)
        let firstCurrent = try XCTUnwrap(space.currentTabs.first?.id)
        let saved = try XCTUnwrap(
            browser.addFolder(title: "Saved", matching: BrowserSpaceRuntimeAssignment(space: space)))
        let current = try XCTUnwrap(browser.createTabFolder([firstCurrent], in: space.id))
        // A device that does not sync its current tabs.
        let device = try BrowserStoredSessionHarness(
            seed: browser.sessionSeed,
            journalData: StoredSyncJournal.fresh(deviceID: UUID(), syncsCurrentTabs: false))
        let records = try await device.heldRecords()
        XCTAssertEqual(records.filter { $0.kind == .folder }.map(\.id), [saved])
        try device.deliverNow(MergeSyncRecords(records: records))
        let refreshed = try XCTUnwrap(device.store.spaceModel(space.id))
        XCTAssertEqual(refreshed.folders.model(current)?.location, .current)
        XCTAssertEqual(refreshed.tabs.model(firstCurrent)?.folderID, current)
    }

    /// One saved tab followed by four open tabs, showing the last one.
    private func makeBrowser() -> BrowserStore {
        var space = SpaceState.Seed.blank(number: 1)
        space.tabs = (0..<5).map { i in
            TabState.Seed(
                id: UUID(), title: "Tab \(i)", url: URL(string: "https://example.com/\(i)"),
                symbol: "globe", placement: i == 0 ? .saved : .current)
        }
        return BrowserStore(
            seed: SessionState.Seed(spaces: [space]),
            showing: space.id, tabs: [space.id: space.tabs[4].id])
    }
}
