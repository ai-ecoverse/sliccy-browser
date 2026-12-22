import XCTest

@testable import Crest

/// The Focus filter shows a Space while its Focus is on, and what the window
/// showed before once it ends: a Space or private browsing, even after Crest
/// relaunched in between. A change of Focus made while no window is up waits
/// for one, and a later change replaces it.
@MainActor
final class BrowserAutomationFocusTests: XCTestCase {
    // MARK: - Types

    /// The windows of a Crest that records what a shortcut showed, with a
    /// window up or not.
    private final class Windows: BrowserAutomationWindows {
        let core: CrestCore
        var shownSpaceID: UUID?
        var showsPrivateBrowsing = false
        var hasWindow = true
        private(set) var shown: [String] = []
        private var waiting: [@MainActor () async -> Void] = []

        var shownTabID: UUID? { nil }

        init(core: CrestCore, showing spaceID: UUID?) {
            self.core = core
            shownSpaceID = spaceID
        }

        /// A window comes up, which runs what waited for one.
        func bringUp() async {
            hasWindow = true
            let work = waiting
            waiting = []
            for piece in work { await piece() }
        }

        func awaitWindow() async {}

        func onNextWindow(_ work: @escaping @MainActor () async -> Void) async {
            if hasWindow { await work() } else { waiting.append(work) }
        }

        func showSpace(_ spaceID: UUID) throws {
            shownSpaceID = spaceID
            showsPrivateBrowsing = false
            shown.append(spaceID.uuidString)
        }

        func openPrivateWindow(at url: URL?) throws {
            showsPrivateBrowsing = true
            shown.append("private")
        }

        func withPage<Value: Sendable>(
            _ tabID: UUID, _ work: @escaping @MainActor (any BrowserAutomationPage) async throws -> Value
        ) async throws -> Value { throw BrowserAutomationFailure.noPage }
        func openTab(_ url: URL, in spaceID: UUID, shows: Bool) throws -> UUID { throw BrowserAutomationFailure.noPage }
        func showTab(_ tabID: UUID, in spaceID: UUID) throws { throw BrowserAutomationFailure.noPage }
        func closeTab(_ tabID: UUID, in spaceID: UUID) async -> Bool { false }
        func openQuickWindow(_ url: URL, in spaceID: UUID) throws { throw BrowserAutomationFailure.noWindow }
        func openPeek(_ url: URL, over tabID: UUID, in spaceID: UUID) throws {
            throw BrowserAutomationFailure.noShownTab
        }
    }

    // MARK: - Variables

    private var suiteName = ""
    private var defaults: UserDefaults!
    private var browser: BrowserStore!
    private var spaces: [UUID] = []

    // MARK: - Actions - Lifecycle

    override func setUp() async throws {
        suiteName = "crest.tests.focus.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let seeds = (0..<3).map { index in
            SpaceState.Seed(
                id: UUID(), profileID: UUID(), name: "Space \(index)", symbol: "circle", accent: .indigo, folders: [],
                tabs: [TabState.Seed(title: "Tab", url: nil, symbol: "globe", placement: .current)])
        }
        browser = BrowserStore.hostingPages(SessionState.Seed(spaces: seeds), showing: seeds[0].id)
        spaces = seeds.map(\.id)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        browser = nil
    }

    // MARK: - Actions - Focus

    func testAFocusEndingAfterARelaunchShowsTheSpaceShownBefore() async throws {
        let (a, b) = (spaces[0], spaces[1])
        let windows = Windows(core: browser.core, showing: a)
        let before = BrowserAutomation(defaults: defaults)
        before.run(windows)
        try await before.focus(on: b)
        XCTAssertEqual(windows.shownSpaceID, b)

        let after = BrowserAutomation(defaults: defaults)
        after.run(windows)
        try await after.focus(on: nil)
        XCTAssertEqual(windows.shown, [b.uuidString, a.uuidString])
    }

    func testAFocusThatStartedOverPrivateBrowsingReturnsToItAfterARelaunch() async throws {
        let windows = Windows(core: browser.core, showing: nil)
        windows.showsPrivateBrowsing = true
        let before = BrowserAutomation(defaults: defaults)
        before.run(windows)
        try await before.focus(on: spaces[1])

        let after = BrowserAutomation(defaults: defaults)
        after.run(windows)
        try await after.focus(on: nil)
        XCTAssertEqual(windows.shown, [spaces[1].uuidString, "private"])
        XCTAssertTrue(windows.showsPrivateBrowsing)
    }

    func testAFocusChangeWaitingForAWindowGivesWayToALaterOne() async throws {
        let windows = Windows(core: browser.core, showing: spaces[0])
        windows.hasWindow = false
        let automation = BrowserAutomation(defaults: defaults)
        automation.run(windows)
        try await automation.focus(on: spaces[1])
        try await automation.focus(on: spaces[2])
        XCTAssertEqual(windows.shown, [])

        await windows.bringUp()
        XCTAssertEqual(windows.shown, [spaces[2].uuidString])
    }
}
