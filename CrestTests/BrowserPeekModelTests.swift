import WebKit
import XCTest

@testable import Crest

@MainActor
final class BrowserPeekModelTests: XCTestCase {
    func testPuttingAwayASharedPinKeepsTheOtherWindowsPageAndTheOtherSpacesPeek() throws {
        let blank = try XCTUnwrap(URL(string: "about:blank"))
        let pin = TabState.Seed(title: "Shared", url: blank, placement: .pinned)
        var seed = SessionState.Seed.subSpaces
        let primary = try XCTUnwrap(seed.spaces.first)
        let child = try XCTUnwrap(seed.spaces.first { $0.membership?.primaryID == primary.id })
        seed.spaces[0].tabs.append(pin)
        let browser = BrowserStore.hostingPages(seed, showing: primary.id, tabs: [primary.id: pin.id])
        let pages = BrowserPagePool(browser: browser)
        let mirror = BrowserPagePool(browser: browser.makeWindowStore(), runtimeStore: pages.runtimeStore)
        pages.select()
        mirror.select()
        let source = try XCTUnwrap(mirror.activePage)
        XCTAssertTrue(pages.activePage === source)
        let coordinator = BrowserTransientBrowsingCoordinator()
        pages.peekRequests = { coordinator.peekRequests }
        pages.removePeek = { coordinator.dismissPeek($0) }

        func openPeek(in space: SpaceModel) throws -> BrowserTransientPageLease {
            XCTAssertNotNil(space.shownTab(pin.id))
            let request = BrowserPeekRequest(
                url: blank, sourceTabID: pin.id, sourceTitle: pin.title,
                spaceAssignment: BrowserSpaceRuntimeAssignment(space: space), trigger: .modifierClick)
            coordinator.presentPeek(request)
            return try XCTUnwrap(pages.makePeekPageLease(request: request, in: space, onDownloadOnlyNavigation: {}))
        }

        let other = try openPeek(in: browser.hostedSpace(child.id))
        let original = try XCTUnwrap(other.page)
        let own = try openPeek(in: browser.hostedSpace(primary.id))
        XCTAssertTrue(browser.closeSessionTab(pin.id, in: primary.id))
        XCTAssertNil(own.page)
        XCTAssertTrue(mirror.activePage === source)
        XCTAssertTrue(other.page === original)
        XCTAssertEqual(coordinator.peekRequests.map(\.spaceID), [child.id])
    }

    func testCrossSpacePromotionRebuildsUnderTheDestinationProfile() throws {
        let context = try makeContext()
        context.model.preparePage(isActive: true)
        let sourcePage = try XCTUnwrap(context.model.pageLease?.page)

        XCTAssertTrue(
            context.model.promote(
                to: BrowserSpaceRuntimeAssignment(space: context.destination)
            )
        )
        XCTAssertTrue(context.model.wasPromoted)
        XCTAssertNil(context.model.pageLease?.page)
        XCTAssertFalse(context.pages.activePage === sourcePage)
        XCTAssertEqual(
            context.pages.activePage?.profileID,
            context.destination.profileID
        )
    }

    func testRelockedSourceRejectsLatePromotionPrepareAndRestore() async throws {
        let context = try makeContext(workspaceKind: .persistent)
        context.model.preparePage(isActive: true)
        let lease = try XCTUnwrap(context.model.pageLease)
        XCTAssertNil(context.browser.updateSpaceAccessPolicy(.deviceOwnerAuthentication, in: context.source.id))
        let lockedSource = try XCTUnwrap(context.browser.spaceModel(context.source.id))

        XCTAssertFalse(
            context.model.promote(
                to: BrowserSpaceRuntimeAssignment(space: context.destination)
            )
        )
        XCTAssertEqual(
            context.browser.spaceModel(context.destination.id)?.tabs.models.count,
            context.destination.tabs.count
        )

        lease.releaseForMemoryPressure()
        context.model.restorePage()
        XCTAssertNil(lease.page)
        XCTAssertNil(context.model.pageLease)
        XCTAssertFalse(context.model.preparePage(isActive: true))
        XCTAssertNil(context.model.pageLease)
        XCTAssertEqual(context.coordinator.peekRequest, context.request)

        let didUnlock = await context.spaceAccess.unlock(lockedSource)
        XCTAssertTrue(didUnlock)
        XCTAssertTrue(context.model.preparePage(isActive: true))
        XCTAssertEqual(
            context.model.pageLease?.assignment,
            BrowserSpaceRuntimeAssignment(space: lockedSource)
        )
    }

    private func makeContext(
        workspaceKind: WorkspaceKind = .private, sourceURL: URL? = nil
    ) throws -> PeekTestContext {
        let source = makeSpace(name: "Source", url: sourceURL)
        let destination = makeSpace(name: "Destination")
        let sourceTabID = try XCTUnwrap(source.tabs.first?.id)
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [source, destination]),
            showing: source.id, tabs: [source.id: sourceTabID],
            credentialVault: InMemoryCredentialVault(),
            workspaceKind: workspaceKind,
            core: .hostingPages()
        )
        let pages = BrowserPagePool(
            browser: browser,
            workspaceKind: workspaceKind,
            usesEphemeralWebsiteDataStores: true
        )
        let request = BrowserPeekRequest(
            url: try XCTUnwrap(URL(string: "about:blank")),
            sourceTabID: sourceTabID,
            sourceTitle: source.settings.name,
            spaceAssignment: BrowserSpaceRuntimeAssignment(space: source),
            trigger: .modifierClick
        )
        let coordinator = BrowserTransientBrowsingCoordinator()
        coordinator.presentPeek(request)
        let spaceAccess = BrowserSpaceAccessController(
            authenticator: BrowserPreviewAuthenticator(result: true)
        )
        // The core refuses a locked Space's pages through the same grants.
        browser.attachSpaceAccess(spaceAccess)
        return PeekTestContext(
            source: source,
            destination: destination,
            browser: browser,
            pages: pages,
            coordinator: coordinator,
            request: request,
            spaceAccess: spaceAccess,
            model: BrowserPeekModel(
                request: request,
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                coordinator: coordinator
            )
        )
    }

    private func makeSpace(name: String, url: URL? = nil) -> SpaceState.Seed {
        let tab = url.map { TabState.Seed(title: name, url: $0, placement: .current) } ?? .startPage()
        return SpaceState.Seed(
            name: name,
            symbol: "circle",
            accent: .indigo,
            folders: [],
            tabs: [tab]
        )
    }

    private struct PeekTestContext {
        let source: SpaceState.Seed
        let destination: SpaceState.Seed
        let browser: BrowserStore
        let pages: BrowserPagePool
        let coordinator: BrowserTransientBrowsingCoordinator
        let request: BrowserPeekRequest
        let spaceAccess: BrowserSpaceAccessController
        let model: BrowserPeekModel
    }
}
