import AppKit
import SwiftUI

/// What the native sidebar list tells the window's reorder state, and what it
/// does for a lift: where its rows and sections lie, so a lift finds them; how
/// far it has scrolled, so their frames follow; the scrolling a lift held at
/// either edge asks for; and the reveal of a tab the window just opened.
///
/// Tab rows are registered as runs of one height each, from the list's own
/// layout, so no row measures itself. A folder or a split measures itself in
/// the list's content, as it always has.
@MainActor
final class SidebarListReorder {
    // MARK: - Static Variables

    /// Thickness of the bands inside the list that advance it while a lift is
    /// held at either vertical edge.
    private static let autoscrollEdgeBand: CGFloat = 56
    /// Most the list moves in one display frame at the outer edge of a band.
    private static let autoscrollMaximumStep: CGFloat = 14
    private static let revealTopMargin = CrestSpacing.small
    private static let revealBottomMargin: CGFloat = CrestLayout.minimumHitTarget
    /// How many times a reveal looks for its row, which may not be laid out
    /// yet: first in the next turn, then while the list draws the way to it.
    private static let revealAttempts = 6
    private static let revealFirstWait: Duration = .milliseconds(40)
    private static let revealRetryWait: Duration = .milliseconds(260)
    /// How many looks a reveal waits for its row before it moves the list
    /// toward where the row is estimated to fall.
    private static let revealEstimateAttempts = 2

    // MARK: - Variables

    weak var list: SidebarListView?
    private weak var state: BrowserSidebarReorderState?
    private var space: BrowserSpaceRuntimeAssignment?
    /// The registry's run for each run of tab rows, by where the run falls
    /// among the list's runs.
    private var runIDs: [UUID] = []
    private var registeredRunCount = 0
    /// The registry's zone for each section, and the zone it last took.
    private var zones: [BrowserSidebarReorderSection: (id: UUID, zone: BrowserSidebarReorderZone)] = [:]
    private var pointerObserverID: UUID?
    private var pointer = CGPoint.zero
    private var isDragging = false
    private var lastOriginY: CGFloat?
    /// Where the list's viewport stood as a lift last saw it.
    private var lastViewportY: CGFloat?
    private lazy var autoscrollClock = BrowserDragAutoscrollClock { [weak self] scale in
        self?.advanceScroll(scale: scale)
    }
    private var takenRevealID: UUID?
    private var revealing: Task<Void, Never>?

    /// How far the list moves each frame for where the pointer holds the
    /// lift: toward the start near the top, toward the end near the foot,
    /// and not at all once the pointer leaves the list for fixed chrome.
    private var autoscrollStep: CGFloat {
        guard let viewport = list?.viewportFrame, !viewport.isEmpty, viewport.contains(pointer) else { return 0 }
        let topDistance = pointer.y - viewport.minY
        if topDistance < Self.autoscrollEdgeBand {
            return -Self.autoscrollMaximumStep * (1 - topDistance / Self.autoscrollEdgeBand)
        }
        let bottomDistance = viewport.maxY - pointer.y
        if bottomDistance < Self.autoscrollEdgeBand {
            return Self.autoscrollMaximumStep * (1 - bottomDistance / Self.autoscrollEdgeBand)
        }
        return 0
    }

    // MARK: - Actions - Registering

    /// Takes the reorder state and Space the list now draws for.
    func configure() {
        guard let list, let configuration = list.configuration else { return }
        let state = configuration.interaction.sidebarReorderState
        let space = BrowserSpaceRuntimeAssignment(space: configuration.context.space)
        if state !== self.state || space != self.space {
            unregister()
            self.state = state
            self.space = space
            state.geometry.register(
                scrollContentOriginProvider: { [weak self] in self?.liveContentOrigin() }, for: list.regionID)
            registerScrollRegion()
        }
    }

    /// Lets the registry go of everything the list registered.
    func disconnect() {
        autoscrollClock.stop()
        stopObservingPointer()
        revealing?.cancel()
        unregister()
        state = nil
        space = nil
    }

    func registerScrollRegion() {
        guard let list, let state, let space, !list.viewportFrame.isEmpty else { return }
        state.geometry.register(scrollRegionFrame: list.viewportFrame, for: list.regionID)
        didMoveViewport(of: list, in: state)
        if list.drag == nil { reportRows(of: list, in: space) }
    }

    /// Registers where the list's runs and sections now lie, follows a lift,
    /// and takes a reveal the window asked for.
    func didLayOut() {
        guard let list, let state, let space else { return }
        // A lift holds what was registered still; rows that make room for it
        // are where the lift laid them, not where they rest.
        if list.drag == nil {
            registerRuns(of: list, in: state, space: space)
            reportRows(of: list, in: space)
        }
        registerZones()
        followDrag(state.isDragging)
        takeReveal()
    }

    /// The place a Space with no pins opens for the first one pushes the list
    /// down as a lift begins, and the lift's rows with it. Nothing else moves
    /// the list under a lift that the core doesn't lay out itself, as it does
    /// the pins' own rows as they come and go.
    private func didMoveViewport(of list: SidebarListView, in state: BrowserSidebarReorderState) {
        let viewportY = list.viewportFrame.minY
        defer { lastViewportY = viewportY }
        guard isDragging || state.isDragging, let lastViewportY, lastViewportY != viewportY,
            list.configuration?.context.space.shownPins.isEmpty == true
        else { return }
        state.geometry.scrollableContentDidMove(
            in: list.regionID, by: CGSize(width: 0, height: viewportY - lastViewportY))
    }

    /// The list scrolled: a lift's rows move with it.
    func didScroll() {
        guard isDragging, let list, let state else { return }
        let originY = list.scrollView.contentView.bounds.origin.y
        defer { lastOriginY = originY }
        guard let lastOriginY, lastOriginY != originY else { return }
        state.geometry.scrollableContentDidMove(
            in: list.regionID, by: CGSize(width: 0, height: lastOriginY - originY))
    }

    private func registerRuns(
        of list: SidebarListView, in state: BrowserSidebarReorderState, space: BrowserSpaceRuntimeAssignment
    ) {
        var runs: [BrowserSidebarReorderGeometry.VirtualRowRun] = []
        var current: (section: BrowserSidebarReorderSection, frame: CGRect, ids: [BrowserSidebarReorderItemID])?
        func close() {
            guard let run = current, !run.ids.isEmpty else { return }
            if runs.count == runIDs.count { runIDs.append(UUID()) }
            var indexByID: [BrowserSidebarReorderItemID: Int] = [:]
            for (index, id) in run.ids.enumerated() { indexByID[id] = index }
            runs.append(
                BrowserSidebarReorderGeometry.VirtualRowRun(
                    id: runIDs[runs.count], space: space, section: run.section, scrollRegionID: list.regionID,
                    frame: run.frame, rowStride: run.frame.height / CGFloat(run.ids.count), itemIDs: run.ids,
                    itemIndexByID: indexByID, visibleIndices: 0..<run.ids.count))
            current = nil
        }
        for (entry, frame) in list.laidOutEntries {
            guard let item = entry.item, item.isTabRow, let section = entry.section else {
                close()
                continue
            }
            if let run = current, run.section == section, abs(run.frame.maxY - frame.minY) < 0.5,
                abs(run.frame.height / CGFloat(run.ids.count) - frame.height) < 0.5
            {
                current?.frame.size.height += frame.height
                current?.ids.append(item.id)
            } else {
                close()
                current = (section, frame, [item.id])
            }
        }
        close()
        for run in runs { state.geometry.register(virtualRun: run) }
        for index in runs.count..<max(runs.count, registeredRunCount) {
            state.geometry.removeVirtualRun(for: runIDs[index], in: space)
        }
        registeredRunCount = runs.count
    }

    /// Tells the window where each tab row lies, in global coordinates, as a
    /// row that measures itself does: a window torn off from another waits
    /// for its tab's row to put that row under the pointer.
    private func reportRows(of list: SidebarListView, in space: BrowserSpaceRuntimeAssignment) {
        guard let windowDrop = list.configuration?.environment.browserSidebarWindowDrop,
            let origin = liveContentOrigin()
        else { return }
        for (entry, frame) in list.laidOutEntries {
            guard let item = entry.item, item.isTabRow, let section = entry.section else { continue }
            windowDrop.didMeasureRow(
                BrowserSidebarReorderRow(
                    id: item.id, space: space, section: section, frame: frame.offsetBy(dx: origin.x, dy: origin.y),
                    parentItemID: nil))
        }
    }

    /// Registers each section as a drop zone while the list shows the Space
    /// the person is on, from where it rests, so a lift finds them the moment
    /// it starts, as it finds the rows; the registry holds those a lift lays
    /// out anew. A section laid out as before keeps its registration, and
    /// scrolling moves none, as they lie in the list's content.
    func registerZones() {
        guard let list, let state, let configuration = list.configuration else { return }
        let environment = configuration.environment
        guard environment.sidebarSpaceIsSelected != false else {
            removeZones()
            return
        }
        var frames: [BrowserSidebarReorderSection: CGRect] = [:]
        for (entry, frame) in list.laidOutEntries {
            guard let section = entry.section else { continue }
            frames[section] = frames[section].map { $0.union(frame) } ?? frame
        }
        for (section, frame) in frames {
            let zone = BrowserSidebarReorderZone(
                target: .section(section), frame: frame, supportsTouch: false,
                space: environment.sidebarSpacePresentation?.assignment)
            guard zones[section]?.zone != zone else { continue }
            let id = zones[section]?.id ?? UUID()
            zones[section] = (id, zone)
            state.geometry.register(
                zone: zone, for: id, sidebarViewportID: environment.browserSidebarDropViewportID,
                scrollRegionID: list.regionID, isContentRelative: true)
        }
        for (section, registered) in zones where frames[section] == nil {
            state.geometry.removeZone(for: registered.id)
            zones[section] = nil
        }
    }

    private func removeZones() {
        for registered in zones.values { state?.geometry.removeZone(for: registered.id) }
        zones = [:]
    }

    private func unregister() {
        guard let state else { return }
        if let space {
            for id in runIDs.prefix(registeredRunCount) { state.geometry.removeVirtualRun(for: id, in: space) }
        }
        registeredRunCount = 0
        removeZones()
        if let list {
            state.geometry.register(scrollContentOriginProvider: nil, for: list.regionID)
            state.geometry.removeScrollRegion(for: list.regionID)
        }
    }

    /// Where the top of the list's content lies in the window, in SwiftUI's
    /// global coordinates, as it has scrolled.
    private func liveContentOrigin() -> CGPoint? {
        guard let list, !list.viewportFrame.isEmpty else { return nil }
        let clip = list.scrollView.contentView.bounds
        return CGPoint(x: list.viewportFrame.minX - clip.origin.x, y: list.viewportFrame.minY - clip.origin.y)
    }

    // MARK: - Actions - Autoscrolling

    private func followDrag(_ isDragging: Bool) {
        guard isDragging != self.isDragging else { return }
        self.isDragging = isDragging
        lastOriginY = list?.scrollView.contentView.bounds.origin.y
        if isDragging, let state {
            pointer = state.pointer
            pointerObserverID = state.addPointerObserver { [weak self] pointer in
                self?.pointer = pointer
                self?.updateAutoscroll()
            }
        } else {
            stopObservingPointer()
        }
        updateAutoscroll()
    }

    private func stopObservingPointer() {
        if let pointerObserverID { state?.removePointerObserver(pointerObserverID) }
        pointerObserverID = nil
    }

    private func updateAutoscroll() {
        guard let list, list.window != nil, isDragging, autoscrollStep != 0 else {
            autoscrollClock.stop()
            return
        }
        autoscrollClock.start(in: list)
    }

    private func advanceScroll(scale: CGFloat) {
        guard let list, isDragging, list.scroll(by: autoscrollStep * scale) else {
            autoscrollClock.stop()
            return
        }
    }

    // MARK: - Actions - Revealing

    /// Takes one request from this window. Like a press on the edge pill,
    /// a tab step can bring the row back immediately after a manual scroll.
    private func takeReveal() {
        guard let list, let configuration = list.configuration, let state else { return }
        let interaction = configuration.interaction
        let space = configuration.context.space
        let showsSavedTabs = configuration.context.showsSavedTabs
        guard let request = interaction.revealRequest, request.spaceID == space.id, !request.isStale,
            request.id != takenRevealID
        else { return }
        takenRevealID = request.id
        interaction.revealRequest = nil
        revealing?.cancel()
        let animates = interaction.tabPreview.isSidebarShown && !configuration.environment.accessibilityReduceMotion
        if request.followsSelection {
            guard configuration.context.isCurrentAndUnlocked, list.shown?.id == request.tabID,
                !isWorkedIn(by: interaction)
            else { return }
            returnToShownTab(animates: animates, minimally: true)
            return
        }
        guard !isHeld(by: interaction) else { return }
        let regionID = list.regionID
        revealing = Task { @MainActor [weak self] in
            for attempt in 0..<Self.revealAttempts {
                // The row may have come in this same turn; the list lays it
                // out and the row registers where it lies on the next.
                try? await Task.sleep(for: attempt == 0 ? Self.revealFirstWait : Self.revealRetryWait)
                guard let self, !Task.isCancelled, !isHeld(by: interaction),
                    let location = request.location(
                        in: space, showsSavedTabs: showsSavedTabs, reorder: state, scrollRegionID: regionID)
                else { return }
                switch location {
                case .placed(let row, let viewport):
                    reveal(row, in: viewport, animates: animates)
                    return
                case .leading(let row, let viewport, let fraction):
                    // Once the row on the way is in view, the list goes to
                    // where the row itself falls, so it draws the row.
                    if !reveal(row, in: viewport, animates: animates) { revealNear(fraction, animates: animates) }
                case .estimated(let fraction):
                    guard attempt >= Self.revealEstimateAttempts else { continue }
                    revealNear(fraction, animates: animates)
                }
            }
        }
    }

    /// Whether the person is busy with the list in a way a reveal must not
    /// move it under: scrolling it, or working in it.
    private func isHeld(by interaction: BrowserSidebarInteractionState) -> Bool {
        list?.isMovedByPerson == true || isWorkedIn(by: interaction)
    }

    /// Whether the person is dragging from the list, naming a folder, or
    /// typing in a field inside it.
    private func isWorkedIn(by interaction: BrowserSidebarInteractionState) -> Bool {
        if interaction.sidebarReorderState.hasLiftInFlight || interaction.editingFolderRequest != nil { return true }
        guard let scrollView = list?.scrollView, let editor = scrollView.window?.firstResponder as? NSTextView,
            editor.isFieldEditor, let field = editor.delegate as? NSView
        else { return false }
        return field.isDescendant(of: scrollView)
    }

    /// Moves the list only as far as `row`, in global coordinates, needs to
    /// be in view, and answers whether it had to move.
    @discardableResult
    private func reveal(_ row: CGRect, in viewport: CGRect, animates: Bool, minimally: Bool = false) -> Bool {
        guard let list else { return false }
        let offset = list.scrollView.contentView.bounds.origin.y
        let below = row.maxY + (minimally ? 0 : Self.revealBottomMargin) - viewport.maxY
        let above = viewport.minY + (minimally ? 0 : Self.revealTopMargin) - row.minY
        let delta: CGFloat
        if below > 0.5 {
            delta = min(below, -above)
        } else if above > 0.5 {
            delta = -above
        } else {
            return false
        }
        list.scroll(to: offset + delta, animates: animates)
        return true
    }

    /// Centers the list on `fraction` of the way down its content.
    private func revealNear(_ fraction: Double, animates: Bool) {
        guard let list, let content = list.scrollView.documentView else { return }
        let viewportHeight = list.scrollView.contentView.bounds.height
        list.scroll(to: content.bounds.height * fraction - viewportHeight / 2, animates: animates)
    }

    // MARK: - Actions - Returning

    /// Lets go of a reveal under way or asked for, which would move the list
    /// away from where a press on the pill takes it.
    func cancelReveal() {
        revealing?.cancel()
        revealing = nil
        guard let configuration = list?.configuration,
            configuration.interaction.revealRequest?.spaceID == configuration.context.space.id
        else { return }
        configuration.interaction.revealRequest = nil
    }

    /// Sets off at once for the shown tab's row, wherever it lies, as a press
    /// on the pill asks: to the row itself where it is laid out, and
    /// otherwise to where it falls in its folder, so the folder draws it. It
    /// looks again as a reveal does, until it finds the row laid out in view.
    /// A scroll, a drag or an edit the person makes meanwhile, or another
    /// tab or Space shown, ends the return.
    func returnToShownTab(animates: Bool, minimally: Bool = false) {
        cancelReveal()
        guard let list, let space = list.configuration?.context.space, let lead = list.shown,
            let entry = globalFrame(of: lead.entryID)
        else { return }
        if lead.isEntry {
            reveal(entry, in: list.viewportFrame, animates: animates, minimally: minimally)
            return
        }
        let (tab, entryID) = (lead.tab, lead.entryID)
        let closedFolderID = lead.closedFolderID(in: space)
        // The rows that can show the tab, the nearest to it first.
        let rowIDs: [BrowserSidebarReorderItemID] = [
            .tab(tab.id), tab.splitGroupID.map { .splitGroup($0) }, closedFolderID.map { .folder($0) },
        ].compactMap { $0 }
        let row =
            placedRow(of: rowIDs, in: entryID)
            ?? estimatedRow(of: closedFolderID ?? tab.id, in: entryID, at: entry, of: space)
        reveal(row, in: list.viewportFrame, animates: animates, minimally: minimally)
        var origin = list.scrollView.contentView.bounds.origin.y
        revealing = Task { @MainActor [weak self] in
            for attempt in 0..<Self.revealAttempts {
                try? await Task.sleep(for: attempt == 0 ? Self.revealFirstWait : Self.revealRetryWait)
                // A scroll from before the press holds nothing here: only one
                // since moves the list from where the return left it.
                guard let self, !Task.isCancelled, let list = self.list, let configuration = list.configuration,
                    configuration.context.space === space, configuration.context.isCurrentAndUnlocked,
                    let shown = list.shown, shown.tab.id == tab.id,
                    shown.entryID == entryID, !isWorkedIn(by: configuration.interaction),
                    abs(list.scrollView.contentView.bounds.origin.y - origin) <= 0.5
                else { return }
                guard let row = placedRow(of: rowIDs, in: entryID) else { continue }
                // A row that had to be followed is looked at once more, as
                // its folder may still move it while it draws.
                guard reveal(row, in: list.viewportFrame, animates: animates, minimally: minimally) else { return }
                origin = list.scrollView.contentView.bounds.origin.y
            }
        }
    }

    /// Where the entry `id` lies, in global coordinates.
    private func globalFrame(of id: SidebarListEntry.ID) -> CGRect? {
        guard let list, let index = list.entryIndex[id], let origin = liveContentOrigin() else { return nil }
        return list.frames[index].offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Where the first of `rowIDs` laid out in the entry `entryID` lies, in
    /// global coordinates. A row registered outside the entry is from before
    /// its folder moved away from there.
    private func placedRow(of rowIDs: [BrowserSidebarReorderItemID], in entryID: SidebarListEntry.ID) -> CGRect? {
        guard let list, let state, let space, let entry = globalFrame(of: entryID) else { return nil }
        for id in rowIDs {
            if let row = state.geometry.frame(ofRow: id, in: space, scrollRegionID: list.regionID),
                row.minY >= entry.minY - 1, row.maxY <= entry.maxY + 1
            {
                return row
            }
        }
        return nil
    }

    /// Where `row` was laid out in the entry `entryID`, in the list's content,
    /// or nil while the entry draws no such row.
    func contentFrame(of row: BrowserSidebarReorderItemID, in entryID: SidebarListEntry.ID) -> CGRect? {
        guard let origin = liveContentOrigin(), let frame = placedRow(of: [row], in: entryID) else { return nil }
        return frame.offsetBy(dx: -origin.x, dy: -origin.y)
    }

    /// Where the row of `rowID` falls in the entry `entryID`, which lies at
    /// `entry`, counting the rows its folder draws as equally tall.
    func estimatedRow(
        of rowID: UUID, in entryID: SidebarListEntry.ID, at entry: CGRect, of space: SpaceModel
    ) -> CGRect {
        guard case .item(.folder(let outermost)) = entryID, rowID != outermost else { return entry }
        // The folder's own title comes first.
        var rowCount = 1
        var found: (top: Int, count: Int)?
        func visit(_ list: SidebarListModel) {
            for row in list.rows {
                let count = row.kind.groupsTabs ? row.members.count + 1 : 1
                if row.id == rowID || row.members.contains(rowID) { found = (rowCount, count) }
                rowCount += count
                if row.kind.opensList, space.folders.model(row.id)?.isCollapsed == false {
                    visit(space.sidebar.inside(row.id))
                }
            }
        }
        visit(space.sidebar.inside(outermost))
        guard let found else { return entry }
        let rowHeight = entry.height / CGFloat(rowCount)
        return CGRect(
            x: entry.minX, y: entry.minY + rowHeight * CGFloat(found.top), width: entry.width,
            height: rowHeight * CGFloat(found.count))
    }
}
