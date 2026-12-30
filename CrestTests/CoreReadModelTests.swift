import Foundation
import Observation
import XCTest

@testable import Crest

/// The read model the core's changes update. Fed the batches the core
/// drained, from the workspace's opening on, it holds what the Swift session
/// copy holds; a batch applied twice changes nothing; and a change notifies
/// only the objects whose values it really changes.
@MainActor
final class CoreReadModelTests: XCTestCase {

    /// The window's model is written by hand for its per-tab slots, so it must
    /// carry every field of the core's `WindowState`: each one is stored, and
    /// a value that differs in every field reads back whole.
    func testTheWindowModelCarriesEveryFieldOfItsRecord() {
        let value = WindowState(
            id: UUID(), workspaceID: UUID(), shownSpaceID: UUID(),
            shownTabs: [ShownTab(spaceID: UUID(), tabID: UUID())],
            splitColumnShares: [SplitColumnShares(groupID: UUID(), shares: [0.5, 0.5])],
            cards: [
                ShownCards(
                    spaceID: UUID(), tabIDs: [UUID(), UUID()], splitGroupID: UUID(), canClearOthers: false,
                    focusedDeck: [], columnShares: [], heldUnloadedTabIDs: [])
            ],
            unavailableCommands: [.duplicateTab, .archiveTab], showsSpaceManager: true, cameForTab: true,
            pinnedRoom: 3)
        let model = WindowStateModel(value)
        XCTAssertEqual(model.value, value)
        let next = WindowState(
            id: value.id, workspaceID: UUID(), shownSpaceID: UUID(),
            shownTabs: [ShownTab(spaceID: UUID(), tabID: nil)], splitColumnShares: [], cards: [],
            unavailableCommands: [.reloadPage], showsSpaceManager: false, cameForTab: false, pinnedRoom: 0)
        model.update(next)
        XCTAssertEqual(model.value, next)
        XCTAssertFalse(model.showsTab(value.shownTabs[0].tabID ?? UUID(), in: value.shownTabs[0].spaceID))
    }

    /// SwiftUI can render while a change is being announced, and a view it
    /// renders there must read the new value, or it keeps the old one and is
    /// never told of the change again. Every kind of read-model object stores
    /// what a change brings before it announces the change.
    func testEveryReadModelObjectStoresAChangeBeforeAnnouncingIt() throws {
        let core = CrestCore.hostingPages()
        var batches: [[Change]] = []
        core.batchApplied = { batches.append($0) }
        let session = SessionState.Seed.preview
        let store = BrowserStore(seed: session, images: [session.spaces[0].tabs[7].id: Data([1])], core: core)
        let state = core.state
        let workspace = try XCTUnwrap(state.workspaces[store.window.workspaceID])
        let space = try XCTUnwrap(workspace.spaces.model(session.spaces[0].id))
        let other = try XCTUnwrap(workspace.spaces.model(session.spaces[1].id))
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let tabs = space.tabs.models
        let (pinned, nextPinned, current) = (tabs[0], tabs[1], tabs[7])
        let folder = try XCTUnwrap(space.folders.models.first)
        let window = try XCTUnwrap(state.windows[store.windowID])
        let page = try XCTUnwrap(store.openReportingPage(for: pinned.id, in: space.id))
        let pageState = try XCTUnwrap(page.state)

        assertStoredFirst(
            "TabStateModel", reading: { pinned.customTitle },
            after: {
                store.setTabCustomTitle("Stored", for: pinned.id, matching: assignment)
            })
        assertStoredFirst(
            "FolderStateModel", reading: { folder.isCollapsed },
            after: {
                store.setFolderCollapsed(folder.id, matching: assignment, isCollapsed: !folder.isCollapsed)
            })
        assertStoredFirst(
            "SpaceSettingsModel", reading: { space.settings.name },
            after: {
                store.updateSpaceIdentity(space.id, name: "Stored", symbol: "book", accent: .teal)
            })
        assertStoredFirst(
            "WindowStateModel", reading: { window.shownTabs },
            after: {
                store.activateSessionTab(nextPinned.id, in: space.id)
            })
        assertStoredFirst(
            "ObservedSet", reading: { window.showsTab(pinned.id, in: space.id) },
            after: {
                store.activateSessionTab(pinned.id, in: space.id)
            })
        assertStoredFirst(
            "SidebarListModel", reading: { space.sidebar.section(.current).rows.map(\.id) },
            after: {
                _ = store.openSessionTab(.page(URL(string: "https://listed.example/")!, title: "Listed"), in: space.id)
            })
        assertStoredFirst(
            "PageStateModel", reading: { pageState.live.title },
            after: {
                store.finishNavigation(of: page, to: URL(string: "https://stored.example/")!, titled: "Stored")
            })
        assertStoredFirst(
            "ObservedList order", reading: { space.tabs.models.map(\.id) },
            after: {
                _ = store.moveSessionTab(nextPinned.id, in: space.id, to: .pinned, before: pinned.id)
            })
        assertStoredFirst(
            "FaviconAssets", reading: { state.favicons.image(of: current.id) },
            after: {
                store.setTabFavicon(Data([2]), iconAccent: nil, for: current.id, matching: assignment)
            })
        assertStoredFirst(
            "WorkspaceModel", reading: { workspace.defaultSpaceID },
            after: {
                store.sendSpaceSettings(
                    SetDefaultSpace(
                        workspaceID: workspace.id,
                        spaceID: workspace.defaultSpaceID == other.id ? space.id : other.id))
            })
        assertStoredFirst(
            "HistoryModel", reading: { space.history.entries.count },
            after: {
                store.seedVisit(to: URL(string: "https://visited.example/")!, titled: "Visited", in: space.id)
            })
        assertStoredFirst(
            "ArchiveModel", reading: { space.archive.entries.count },
            after: {
                store.closeTab(current.id, in: space.id)
            })

        // The rest is changed directly, on a read model no workspace's windows follow.
        let detached = CoreState()
        for batch in batches { apply(batch, to: detached) }
        let detachedSpace = try XCTUnwrap(detached.workspaces[workspace.id]?.spaces.model(space.id))
        assertStoredFirst(
            "ObservedList membership", reading: { detachedSpace.tabs.model(pinned.id) != nil },
            after: {
                detachedSpace.apply(
                    TabsChanged(
                        workspaceID: workspace.id, spaceID: space.id, updated: [], removed: [pinned.id], order: nil))
            })
        let split = SplitGroupState(
            id: UUID(), customTitle: "Stored", titleModifiedAt: nil, customIconSymbol: nil, iconModifiedAt: nil,
            tint: nil, tintModifiedAt: nil, isCollapsed: false, collapseModifiedAt: nil, isCompact: false,
            compactModifiedAt: nil, isCollapsedToIcons: false, iconCollapseModifiedAt: nil, displayTitle: "Stored",
            displayEmojiIcon: nil)
        assertStoredFirst(
            "SpaceModel", reading: { detachedSpace.splitGroups },
            after: {
                detachedSpace.apply(SplitGroupsChanged(workspaceID: workspace.id, spaceID: space.id, groups: [split]))
            })
        let workspaceID = UUID()
        assertStoredFirst(
            "CoreState.workspaces", reading: { detached.workspaces[workspaceID] != nil },
            after: {
                WorkspaceOpened(
                    workspaceID: workspaceID, kind: .private,
                    session: SessionState(
                        spaces: [], defaultSpaceID: nil, disposableSeedMarker: nil, spaceDeletions: [],
                        appPreferences: nil, spaceGroups: [])
                ).apply(to: detached)
            })
        let windowID = UUID()
        assertStoredFirst(
            "CoreState.windows", reading: { detached.windows[windowID] != nil },
            after: {
                WindowChanged(
                    window: WindowState(
                        id: windowID, workspaceID: workspaceID, shownSpaceID: UUID(), shownTabs: [],
                        splitColumnShares: [], cards: [], unavailableCommands: [], showsSpaceManager: false,
                        cameForTab: false, pinnedRoom: 0)
                ).apply(to: detached)
            })
        let pageID = UUID()
        assertStoredFirst(
            "CoreState.pages", reading: { detached.pages[pageID] != nil },
            after: {
                PageOpened(
                    page: PageState(
                        id: pageID, workspaceID: workspaceID, spaceID: UUID(), tabID: nil, engine: .webKit,
                        phase: .opening, live: .blank, siteControlDocument: nil, windowID: windowID,
                        mediaDocument: nil)
                ).apply(to: detached)
            })
        assertStoredFirst(
            "CoreState values", reading: { detached.storageFailure },
            after: {
                StorageFailed(reason: .diskFull).apply(to: detached)
            })
    }

    /// The sidebar draws each row from its own tab and each list from its own
    /// rows, so a new title or icon redraws one row, a move redraws the moved
    /// row and the one list it moves within, and showing another tab redraws
    /// the two rows it concerns. Every other row, folder and list hears nothing.
    func testATitleAMoveAndAShownTabTellOnlyTheRowsAndListsTheyConcern() throws {
        let session = SessionState.Seed.preview
        let store = BrowserStore(seed: session, core: .hostingPages())
        let state = store.core.state
        let space = try XCTUnwrap(store.spaceModel(session.spaces[0].id))
        let window = try XCTUnwrap(state.windows[store.windowID])
        let folder = try XCTUnwrap(space.folders.models.first)
        let tabs = space.tabs.models
        let (first, unrelated, moved, filed, titled) = (tabs[0].id, tabs[1].id, tabs[2].id, tabs[4].id, tabs[7].id)
        store.activateSessionTab(titled, in: space.id)
        let page = try XCTUnwrap(store.openReportingPage(for: titled, in: space.id))

        var readers: [String: @MainActor () -> Void] = [
            "folder": { _ = space.folders.model(folder.id)?.value },
            "folder list": { _ = space.sidebar.inside(folder.id).rows },
            "pinned list": { _ = space.sidebar.section(.pinned).rows },
            "saved list": { _ = space.sidebar.section(.saved).rows },
            "current list": { _ = space.sidebar.section(.current).rows },
        ]
        for (name, id) in ["unrelated": unrelated, "moved": moved, "filed": filed, "titled": titled] {
            readers[name] = {
                _ = space.tabs.model(id)?.value
                _ = state.favicons.icon(of: id)
                _ = window.showsTab(id, in: space.id)
            }
        }

        assertTold(["titled"], of: readers) {
            store.setTabCustomTitle("Named", for: titled, matching: BrowserSpaceRuntimeAssignment(space: space))
        }
        assertTold(["titled"], of: readers) {
            store.finishNavigation(
                of: page, to: URL(string: "https://titled.example/")!, titled: "Titled", icon: Data([1]))
        }
        assertTold(["moved", "pinned list"], of: readers) {
            _ = store.moveSessionTab(moved, in: space.id, to: .pinned, before: first)
        }
        assertTold(["titled", "moved"], of: readers) {
            store.activateSessionTab(moved, in: space.id)
        }
    }

    /// A Space sent again whole beside a new one goes after the Spaces that
    /// stay, unless the core names the order, and keeps its object. Applying
    /// the batch again changes neither.
    func testASpaceSentAgainBesideANewOneKeepsItsPlaceWhenTheBatchRepeats() throws {
        var seeds = ["A", "B", "C", "D"].map { SpaceState.Seed(name: $0, tabs: []) }
        let opened = try CrestCore.answer(DetachedSession(seed: SessionState.Seed(spaces: Array(seeds.prefix(3)))))
        seeds[1].settings.name = "B again"
        let sent = try CrestCore.answer(DetachedSession(seed: SessionState.Seed(spaces: seeds))).spaces
        let ids = seeds.map(\.id)
        let named = [ids[3], ids[1], ids[0], ids[2]]
        let cases: [(order: [UUID]?, expected: [UUID])] = [(nil, [ids[0], ids[2], ids[1], ids[3]]), (named, named)]
        for (order, expected) in cases {
            let state = CoreState()
            let workspaceID = UUID()
            let opening = WorkspaceOpened(workspaceID: workspaceID, kind: .private, session: opened)
            apply([.workspaceOpened(opening)], to: state)
            let spaces = try XCTUnwrap(state.workspaces[workspaceID]).spaces
            let held = try XCTUnwrap(spaces.model(ids[1]))
            let change = SpacesChanged(
                workspaceID: workspaceID, added: [sent[1], sent[3]], removed: [ids[1]], order: order)
            for delivery in ["first delivery", "repeat"] {
                apply([.spacesChanged(change)], to: state)
                XCTAssertEqual(spaces.models.map(\.id), expected, delivery)
                XCTAssertIdentical(spaces.model(ids[1]), held, delivery)
                XCTAssertEqual(held.settings.name, "B again", delivery)
            }
        }
    }

    // MARK: - Helpers

    /// Changes something with `change` and asserts that a reader told of the
    /// change, while it is announced, reads what `read` reads after it.
    private func assertStoredFirst<Value: Equatable>(
        _ kind: String, reading read: @escaping @MainActor () -> Value, after change: () -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let before = read()
        let announcement = Announcement(reading: read)
        change()
        let after = read()
        XCTAssertNotEqual(after, before, "\(kind): the change changed nothing.", file: file, line: line)
        XCTAssertEqual(
            announcement.seen, after, "\(kind): a reader told of the change read the old value.", file: file,
            line: line)
    }

    /// Changes something with `change` and asserts that exactly the readers
    /// `expected` names are told of it.
    private func assertTold(
        _ expected: Set<String>, of readers: [String: @MainActor () -> Void], after change: () -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let announcements = readers.mapValues { Announcement(reading: $0) }
        change()
        let told = Set(announcements.filter { $0.value.seen != nil }.keys)
        XCTAssertEqual(told, expected, file: file, line: line)
    }

    private func apply(_ batch: [Change], to state: CoreState) {
        for change in batch { change.apply(to: state) }
        state.finishBatch()
    }
}

/// What a reader read when it was told of a change, as SwiftUI reads when it
/// renders during the change's announcement.
@MainActor
private final class Announcement<Value> {
    private(set) var seen: Value?

    init(reading read: @escaping @MainActor () -> Value) {
        withObservationTracking {
            _ = read()
        } onChange: { [self] in
            MainActor.assumeIsolated { seen = read() }
        }
    }
}
