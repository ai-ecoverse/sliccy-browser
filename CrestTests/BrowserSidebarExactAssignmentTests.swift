import AppKit
import Foundation
import SwiftUI
import XCTest

@testable import Crest

@MainActor
final class BrowserSidebarExactAssignmentTests: XCTestCase {
    func testCapturedTabCloseRejectsAReplacementBrowsingProfile() throws {
        let context = makeContext()
        let assignment = BrowserSpaceRuntimeAssignment(space: context.source)
        replaceProfile(of: context.source, in: context.store)

        XCTAssertFalse(
            context.store.closeTab(
                context.sourceTab.id,
                matching: assignment
            )
        )
        XCTAssertTrue(
            try XCTUnwrap(context.store.spaceModel(context.source.id))
                .tabs.contains(context.sourceTab.id)
        )
    }

    func testSelectionYieldsOnlyInsideTheLiveCloseControl() {
        let state = BrowserSidebarReorderState()
        let space = BrowserSpaceRuntimeAssignment(spaceID: fixedUUID(10), profileID: fixedUUID(11))
        let other = BrowserSpaceRuntimeAssignment(spaceID: fixedUUID(12), profileID: fixedUUID(13))
        let sidebar = UUID()
        let scroll = UUID()
        let owner = UUID()
        let item = BrowserSelectionItemID.tab(UUID())
        let viewport = CGRect(x: 0, y: 60, width: 230, height: 100)
        state.geometry.register(sidebarViewport: viewport, for: sidebar)
        state.geometry.register(scrollRegionFrame: viewport, for: scroll)
        state.geometry.register(scrollContentOrigin: CGPoint(x: 0, y: 60), for: scroll)
        state.geometry.register(
            selectionTarget: item, in: space, frame: CGRect(x: 0, y: 20, width: 230, height: 36),
            for: UUID(), sidebarViewportID: sidebar, scrollRegionID: scroll, isContentRelative: true)
        let control = BrowserSidebarReorderGeometry.SelectionControl(
            space: space, frame: CGRect(x: 202, y: 24, width: 28, height: 28),
            sidebarViewportID: sidebar, scrollRegionID: scroll, isContentRelative: true)
        state.geometry.updateSelectionControl(control, for: owner)

        XCTAssertTrue(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 98), in: space))
        XCTAssertFalse(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 98), in: other))
        XCTAssertFalse(state.geometry.containsSelectionControl(at: CGPoint(x: 60, y: 98), in: space))
        XCTAssertEqual(state.geometry.selectionItem(at: CGPoint(x: 60, y: 98), in: space), item)

        state.geometry.register(scrollContentOrigin: CGPoint(x: 0, y: 20), for: scroll)
        XCTAssertFalse(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 98), in: space))
        XCTAssertFalse(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 58), in: space))
        XCTAssertTrue(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 65), in: space))

        state.geometry.updateSelectionControl(nil, for: owner)
        XCTAssertFalse(state.geometry.containsSelectionControl(at: CGPoint(x: 216, y: 65), in: space))
        XCTAssertEqual(state.geometry.selectionItem(at: CGPoint(x: 216, y: 65), in: space), item)
    }

    func testRepeatedPressTargetsTheCurrentCloseButtonWithoutBreakingRowDoubleClicks() throws {
        let seed = SessionState.Seed.subSpaces
        let work = try XCTUnwrap(seed.spaces.first)
        let id = try XCTUnwrap(work.tabs.first { $0.placement == .current && $0.url != nil }).id
        let browser = BrowserStore.hostingPages(seed, showing: work.id, tabs: [work.id: id])
        let assignment = BrowserSpaceRuntimeAssignment(space: work)
        let interaction = BrowserSidebarInteractionState.connected(to: browser)
        let access = BrowserSpaceAccessController()
        let space = try XCTUnwrap(browser.presentedUnlockedSpace(matching: assignment, accessController: access))
        let frame = CGRect(x: 0, y: 0, width: 240, height: 40)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let monitor = BrowserTabSelectionMonitor.SelectionView(frame: frame)
        monitor.browser = browser
        monitor.assignment = assignment
        monitor.spaceAccess = access
        monitor.sidebarInteraction = interaction
        window.contentView = monitor

        let owner = UUID()
        let control = BrowserSidebarReorderGeometry.SelectionControl(
            space: assignment, frame: CGRect(x: 202, y: 6, width: 28, height: 28),
            sidebarViewportID: nil, scrollRegionID: nil, isContentRelative: false)
        func mouse(_ type: NSEvent.EventType, _ count: Int, x: CGFloat = 216) throws -> NSEvent {
            try XCTUnwrap(
                NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: 20), modifierFlags: [], timestamp: 1,
                    windowNumber: window.windowNumber, context: nil, eventNumber: count, clickCount: count, pressure: 1)
            )
        }

        let state = interaction.sidebarReorderState
        state.geometry.updateSelectionControl(control, for: owner)
        XCTAssertNotNil(monitor.handle(try mouse(.leftMouseDown, 1)))
        XCTAssertNotNil(monitor.handle(try mouse(.leftMouseUp, 1)))

        // The next row gets the press before its button appears. Releasing
        // away from that button cancels the close.
        state.geometry.updateSelectionControl(nil, for: owner)
        state.geometry.register(
            row: BrowserSidebarReorderRow(
                id: .tab(id), space: assignment, section: .tabs(placement: .current, folderID: nil), frame: frame),
            owner: UUID(), scrollRegionID: nil, isContentRelative: true)
        XCTAssertNil(monitor.handle(try mouse(.leftMouseDown, 2)))
        state.geometry.updateSelectionControl(control, for: owner)
        XCTAssertNil(monitor.handle(try mouse(.leftMouseUp, 2, x: 50)))
        XCTAssertTrue(space.tabs.contains(id))

        XCTAssertNil(monitor.handle(try mouse(.leftMouseDown, 3)))
        XCTAssertNil(monitor.handle(try mouse(.leftMouseUp, 3)))
        XCTAssertFalse(space.tabs.contains(id))

        state.geometry.updateSelectionControl(nil, for: owner)
        XCTAssertEqual(monitor.handle(try mouse(.leftMouseDown, 1))?.clickCount, 1)
        XCTAssertEqual(monitor.handle(try mouse(.leftMouseDown, 2))?.clickCount, 2)
    }

    func testSharedPinShowsOnlyInTheSpaceWhoseWindowSlotShowsIt() throws {
        let seed = SessionState.Seed.subSpaces
        let work = try XCTUnwrap(seed.spaces.first)
        let child = try XCTUnwrap(seed.spaces.first { $0.membership?.primaryID == work.id })
        let sharedPin = try XCTUnwrap(work.tabs.first { $0.placement == .pinned })
        let childTab = try XCTUnwrap(child.tabs.first { $0.placement == .current })
        let browser = BrowserStore.hostingPages(
            seed,
            showing: child.id,
            tabs: [work.id: sharedPin.id, child.id: childTab.id]
        )

        let childContext = try XCTUnwrap(browser.sidebarListContext(for: child.id))
        let workContext = try XCTUnwrap(browser.sidebarListContext(for: work.id))

        XCTAssertFalse(childContext.shows(sharedPin.id))
        XCTAssertTrue(childContext.shows(childTab.id))
        XCTAssertTrue(workContext.shows(sharedPin.id))
    }

    func testSpaceManagerClosesTheInactiveSubSpaceTabWithoutChangingTheShownTab() throws {
        let seed = SessionState.Seed.subSpaces
        let work = try XCTUnwrap(seed.spaces.first)
        let child = try XCTUnwrap(seed.spaces.first { $0.membership?.primaryID == work.id })
        let shown = try XCTUnwrap(work.tabs.first { $0.placement == .current && $0.url != nil })
        let target = try XCTUnwrap(child.tabs.first { $0.placement == .current })
        let browser = BrowserStore.hostingPages(seed, showing: work.id, tabs: [work.id: shown.id])
        var context = try XCTUnwrap(browser.sidebarListContext(for: child.id))
        let assignment = context.assignment

        context.closeTab(target.id, matching: assignment)
        XCTAssertTrue(context.space.tabs.contains(target.id))
        XCTAssertTrue(context.space.archive.entries.isEmpty)

        context.actsAsShown = true
        context.closeTab(target.id, matching: assignment)
        XCTAssertFalse(context.space.tabs.contains(target.id))
        XCTAssertEqual(context.space.archive.entries.map(\.tab.id), [target.id])
        XCTAssertEqual(browser.selectedSpaceID, work.id)
        XCTAssertEqual(browser.shownTab?.id, shown.id)
    }

    func testFolderTabAuxiliaryClickSurvivesMoveCollapseAndOwnerOverlap() throws {
        let folderID = UUID()
        let subFolderID = UUID()
        let collapsedFolderID = UUID()
        let folderTabID = UUID()
        let collapsedFolderTabID = UUID()
        let unfiledSavedTabID = UUID()
        let currentTabID = UUID()
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let folder = FolderState.Seed(id: folderID, title: "Work", location: .saved, isCollapsed: false)
        let subFolder = FolderState.Seed(
            id: subFolderID, title: "Sub", location: .saved, parentID: folderID, isCollapsed: false)
        let collapsedFolder = FolderState.Seed(
            id: collapsedFolderID, title: "Collapsed", location: .saved, isCollapsed: true)
        let folderTab = TabState.Seed(
            id: folderTabID, title: "Folder Tab", url: url, placement: .saved, folderID: folderID)
        let collapsedFolderTab = TabState.Seed(
            id: collapsedFolderTabID, title: "Collapsed Folder Tab", url: url, placement: .saved,
            folderID: collapsedFolderID)
        let unfiledSavedTab = TabState.Seed(id: unfiledSavedTabID, title: "Unfiled Saved", url: url, placement: .saved)
        let currentTab = TabState.Seed(id: currentTabID, title: "Current Tab", url: url, placement: .current)
        var space = SpaceState.Seed.blank(number: 1)
        space.folders = [folder, subFolder, collapsedFolder]
        space.tabs = [folderTab, collapsedFolderTab, unfiledSavedTab, currentTab]

        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [space]),
            showing: space.id,
            tabs: [space.id: currentTabID]
        )
        let spaceAccess = BrowserSpaceAccessController()
        let interaction = BrowserSidebarInteractionState.connected(to: browser)
        let liveSpace = try XCTUnwrap(browser.shownSpace)
        let assignment = BrowserSpaceRuntimeAssignment(space: liveSpace)
        let capabilities = BrowserInteractionCapabilities()

        var unloadedTabIDs: [UUID] = []
        browser.core.follow(TabPagePutAway.self, owner: browser) { unloadedTabIDs.append($0.tabID) }
        let pageAccess = BrowserSidebarPageAccess(
            containsResidentPage: { id in
                id == folderTabID || id == collapsedFolderTabID || id == unfiledSavedTabID || id == currentTabID
            },
            containsResidentPageMatching: {
                $0.tabID == folderTabID || $0.tabID == collapsedFolderTabID || $0.tabID == unfiledSavedTabID
                    || $0.tabID == currentTabID
            },
            siteThemeIconAccent: { _ in nil },
            residencyRevision: { 1 },
            selectPages: {},
            deactivatePagePresentation: {},
            downloadCenter: BrowserDownloadCenter()
        )
        let tabActions = BrowserSidebarTabActions(
            assignment: assignment,
            browser: browser,
            reorderState: interaction.sidebarReorderState,
            spaceAccess: spaceAccess,
            syncPagesAfterMutation: {},
            pullFavicon: { _, _ in nil }
        )
        let windowModel = try XCTUnwrap(browser.windowModel)
        let listContext = BrowserSidebarListContext(
            space: liveSpace,
            window: windowModel,
            favicons: browser.core.state.favicons,
            browser: browser,
            spaceAccess: spaceAccess,
            pageAccess: pageAccess,
            tabActions: tabActions,
            capabilities: capabilities,
            select: { _ in }
        )

        let rootView = VStack(spacing: 0) {
            Color.clear.frame(height: 100)
            SidebarListPane(
                context: listContext, tabListHover: BrowserSidebarTabListHover(), openNewTab: {},
                selectionStage: BrowserSidebarSelectionStage()
            ) {
                Color.clear
            }
        }
        .environment(interaction)
        .environment(\.sidebarSpacePresentation, SidebarSpacePresentation(space: liveSpace, isUnlocked: true))
        .environment(\.sidebarSpaceIsSelected, true)
        .frame(width: 260, height: 600)

        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 260, height: 600),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(x: 0, y: 0, width: 260, height: 600)
        window.contentView = hosting
        window.orderFront(nil)
        defer { window.orderOut(nil) }

        func pump(_ ticks: Int = 10) {
            for _ in 0..<ticks { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04)) }
        }
        pump()

        let state = interaction.sidebarReorderState

        // Moving an unfiled saved tab into a folder must keep auxiliary-click hit-testing intact.
        browser.moveTab(unfiledSavedTabID, to: .saved, folderID: folderID, before: nil)
        pump(12)
        let movedFrame = try XCTUnwrap(state.geometry.frame(ofRow: .tab(unfiledSavedTabID), in: assignment))
        let movedMid = CGPoint(x: movedFrame.midX, y: movedFrame.midY)
        XCTAssertEqual(state.geometry.auxiliaryClickTabID(at: movedMid, in: assignment), unfiledSavedTabID)
        XCTAssertEqual(state.geometry.selectionItem(at: movedMid, in: assignment), .tab(unfiledSavedTabID))

        // Running the middle-click action unloads the moved saved tab inside the folder.
        let movedTab = try XCTUnwrap(liveSpace.tabs.model(unfiledSavedTabID))
        let movedConfig = BrowserSidebarTabRowConfiguration(
            tab: movedTab, context: listContext, isSelected: false, isLoaded: true, isSplitGroupMember: false)
        BrowserTabMiddleClickAction(for: movedTab.placement).perform(on: movedConfig)
        XCTAssertEqual(unloadedTabIDs, [unfiledSavedTabID])

        // Expanding a collapsed folder resolves its tabs for auxiliary clicks.
        browser.setFolderCollapsed(collapsedFolderID, matching: assignment, isCollapsed: false)
        pump(12)
        let expandedFrame = try XCTUnwrap(state.geometry.frame(ofRow: .tab(collapsedFolderTabID), in: assignment))
        XCTAssertEqual(
            state.geometry.auxiliaryClickTabID(
                at: CGPoint(x: expandedFrame.midX, y: expandedFrame.midY), in: assignment),
            collapsedFolderTabID)

        // Collapsing a folder with a subfolder keeps its loaded tab hit-testable.
        browser.setFolderCollapsed(folderID, matching: assignment, isCollapsed: true)
        pump(12)
        let keptFrame = try XCTUnwrap(state.geometry.frame(ofRow: .tab(folderTabID), in: assignment))
        XCTAssertEqual(
            state.geometry.auxiliaryClickTabID(at: CGPoint(x: keptFrame.midX, y: keptFrame.midY), in: assignment),
            folderTabID)

        // Departing owner clearing selection-disabled must not unmask a surviving owner.
        let ownerA = UUID()
        let ownerB = UUID()
        state.geometry.setRowSelectionDisabled(true, for: .tab(folderTabID), in: assignment, owner: ownerA)
        state.geometry.setRowSelectionDisabled(true, for: .tab(folderTabID), in: assignment, owner: ownerB)
        state.geometry.setRowSelectionDisabled(false, for: .tab(folderTabID), in: assignment, owner: ownerA)
        XCTAssertNil(state.geometry.selectionItem(at: CGPoint(x: keptFrame.midX, y: keptFrame.midY), in: assignment))
        state.geometry.setRowSelectionDisabled(false, for: .tab(folderTabID), in: assignment, owner: ownerB)
        XCTAssertEqual(
            state.geometry.selectionItem(at: CGPoint(x: keptFrame.midX, y: keptFrame.midY), in: assignment),
            .tab(folderTabID))

        // Non-content-relative rows (e.g. pinned tiles or folder preview cards) must not double-match.
        let externalTabID = UUID()
        let externalOwner = UUID()
        let externalFrame = CGRect(x: 300, y: 120, width: 220, height: 36)
        state.geometry.register(
            row: BrowserSidebarReorderRow(
                id: .tab(externalTabID), space: assignment,
                section: .tabs(placement: .saved, folderID: collapsedFolderID), frame: externalFrame),
            owner: externalOwner,
            scrollRegionID: nil,
            isContentRelative: false
        )
        XCTAssertNil(
            state.geometry.auxiliaryClickTabID(
                at: CGPoint(x: externalFrame.midX, y: externalFrame.midY), in: assignment))
        state.geometry.removeRow(.tab(externalTabID), owner: externalOwner)
    }

    private func makeContext(sourceIsProtected: Bool = false) -> (
        store: BrowserStore,
        source: SpaceState.Seed,
        destination: SpaceState.Seed,
        sourceTab: TabState.Seed
    ) {
        let sourceTab = TabState.Seed(
            id: fixedUUID(1),
            title: "Source tab",
            url: nil,
            placement: .current,
            lastActivatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let destinationTab = TabState.Seed.startPage(
            id: fixedUUID(2),
            lastActivatedAt: Date(timeIntervalSince1970: 1_700_000_001)
        )
        let source = SpaceState.Seed(
            id: fixedUUID(3),
            profileID: fixedUUID(4),
            name: "Source",
            symbol: "1.circle",
            accent: .indigo,
            folders: [],
            tabs: [sourceTab],
            accessPolicy: sourceIsProtected
                ? .deviceOwnerAuthentication
                : .open
        )
        let destination = SpaceState.Seed(
            id: fixedUUID(5),
            profileID: fixedUUID(6),
            name: "Destination",
            symbol: "2.circle",
            accent: .rose,
            folders: [],
            tabs: [destinationTab]
        )
        let store = BrowserStore(seed: SessionState.Seed(spaces: [source, destination]), core: .hostingPages())
        return (store, source, destination, sourceTab)
    }

    private func replaceProfile(
        of space: SpaceState.Seed,
        in store: BrowserStore
    ) {
        store.replaceProfileForTesting(of: space.id, with: fixedUUID(7))
    }

    private func fixedUUID(_ suffix: UInt8) -> UUID {
        UUID(
            uuid: (
                0x53, 0x49, 0x44, 0x45, 0x42, 0x41, 0x52, 0x2D,
                0x45, 0x58, 0x41, 0x43, 0x54, 0x00, 0x00, suffix
            )
        )
    }

}
