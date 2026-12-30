import XCTest

@testable import CrestMobile

/// The managed account's Space in the app: no DevTools client reaches its
/// pages, and what the app keeps of it lies in the Space's own folder.
@MainActor
final class ManagedSpaceTests: XCTestCase {
    func testADevToolsClientReachesNoPageOfTheManagedSpace() async throws {
        let own = SpaceState.Seed(
            name: "Own",
            tabs: [TabState.Seed(title: "Own", url: URL(string: "https://own.crest.test/"), placement: .current)])
        var managed = SpaceState.Seed(
            name: "Work",
            tabs: [TabState.Seed(title: "Plan", url: URL(string: "https://intranet.crest.test/"), placement: .current)])
        managed.isManaged = true
        managed.settings.credentialPreferences.isEnabled = false
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [own, managed]), showing: managed.id,
            tabs: [own.id: own.tabs[0].id, managed.id: managed.tabs[0].id])
        let pages = MobileBrowserPageStore(browser: browser, usesEphemeralWebsiteDataStores: true)
        let access = BrowserSpaceAccessController()
        browser.attachSpaceAccess(access)
        let devTools = MobileBrowserDevTools(
            stores: MobileBrowserPageStoreRegistry(primary: pages), spaceAccess: access)
        let plan = managed.tabs[0].id.uuidString

        XCTAssertTrue(devTools.targets().isEmpty)
        let session = await devTools.attach(plan) { _ in }
        XCTAssertNil(session)
        let opened = await devTools.openTarget(
            url: try XCTUnwrap(URL(string: "https://elsewhere.crest.test/")), inBackground: true)
        XCTAssertNil(opened)
        XCTAssertFalse(devTools.closeTarget(plan))
        XCTAssertFalse(devTools.activateTarget(plan))

        browser.selectSpace(own.id)
        XCTAssertEqual(devTools.targets().map(\.id), [own.tabs[0].id.uuidString])
    }

    func testWhatTheAppKeepsOfTheManagedSpaceLiesInItsFolder() throws {
        var managed = SpaceState.Seed(name: "Work", tabs: [.startPage()])
        managed.isManaged = true
        managed.settings.credentialPreferences.isEnabled = false
        let own = SpaceState.Seed(name: "Own", tabs: [.startPage()])
        let browser = BrowserStore(seed: SessionState.Seed(spaces: [own, managed]))
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let kept = ["ManagedSpace", "ManagedSpaceRecord"].map { storage.appendingPathComponent($0, isDirectory: true) }
        for folder in kept { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let archive = BrowserTabStateArchive(rootDirectory: URL(fileURLWithPath: "/archive", isDirectory: true))
        let folder = ManagedSpaceFolder.shared

        folder.keep(try XCTUnwrap(browser.spaceModel(managed.id)), in: storage)

        let tab = UUID()
        XCTAssertTrue(
            archive.stateFileURL(profileID: managed.ownProfileID, tabID: tab).path.hasPrefix(
                storage.path + "/ManagedSpace/TabState/"))
        XCTAssertTrue(archive.stateFileURL(profileID: own.ownProfileID, tabID: tab).path.hasPrefix("/archive/"))
        XCTAssertEqual(folder.downloads(forSpace: managed.id)?.path, storage.path + "/ManagedSpace/Downloads")
        XCTAssertNil(folder.downloads(forSpace: own.id))
        XCTAssertEqual(
            folder.staging(for: storage.appendingPathComponent("ManagedSpace/Downloads/plan.pdf"))?.path,
            storage.path + "/ManagedSpace/Download Staging")
        XCTAssertNil(folder.staging(for: storage.appendingPathComponent("ManagedSpaces/plan.pdf")))
        for folder in kept {
            XCTAssertEqual(
                try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true,
                folder.lastPathComponent)
        }
    }
}
