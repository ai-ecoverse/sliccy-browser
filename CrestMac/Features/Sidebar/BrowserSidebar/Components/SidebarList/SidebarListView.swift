import AppKit
import Observation
import SwiftUI

/// The Mac sidebar's list of saved and current tabs, laid out, scrolled and
/// moved by AppKit and Core Animation, with each row drawn by SwiftUI in a
/// hosting view of its own.
///
/// The list reads the Space's rows as the shared list composes them, stacks
/// them at their heights, and hosts only the rows on screen and a band
/// either side, handing a row that leaves to the next one that comes. When
/// the rows change, everything that stays glides from where it showed to
/// where it lies, a row that comes fades in, and one that goes fades out,
/// each on the render server at the display's full rate, so SwiftUI draws
/// the rows that changed once rather than the whole list on every frame.
/// Scrolling moves the rows without SwiftUI at all. With VoiceOver or Switch
/// Control on, the list hosts every row, so each one can be reached.
///
/// `SidebarListSelection` moves the selection between the rows, to the
/// list's edges and to the pinned tiles above the list. What each row draws
/// is in `SidebarListView+Rows`.
@MainActor
final class SidebarListView: NSView {
    // MARK: - Types

    /// Everything the list draws from, which SwiftUI hands it each update.
    struct Configuration {
        var context: BrowserSidebarListContext
        var environment: EnvironmentValues
        var interaction: BrowserSidebarInteractionState
        var tabListHover: BrowserSidebarTabListHover
        var openNewTab: () -> Void
    }

    /// What a lift does to the list: the rows it carries, which close up,
    /// and the gap that opens where it would land, by section.
    struct DragLayout: Equatable {
        var liftedIDs: Set<BrowserSidebarReorderItemID> = []
        var liftOwnerID: BrowserSidebarReorderItemID?
        var gaps: [BrowserSidebarReorderSection: Gap] = [:]

        struct Gap: Equatable {
            let anchor: BrowserSidebarReorderGapAnchor
            let height: CGFloat
        }
    }

    /// The appearance the rows' heights follow, which measures them again
    /// when it changes.
    struct RowMetrics: Equatable {
        var tabScale: Double
        var hasBorders: Bool
        var density: BrowserSidebarDensity
    }

    /// The list as one read of the Space gives it.
    struct Snapshot {
        var entries: [SidebarListEntry]
        /// Whether the list shows another tab as selected besides `shown`, as
        /// the Space manager may: each then draws its own selection.
        var showsSeveral: Bool
        /// The tab the window shows in the list, wherever it lies, or in a
        /// pinned tile above it, which the selection follows.
        var shown: SidebarListLead?
        /// The pinned tiles that show selected for the tab the window shows
        /// in another Space, as the Spaces of a group share their pins.
        var pinsShownElsewhere: Set<UUID>
        var selectorStyle: SidebarListSelectorStyle
        var drag: DragLayout?
        var metrics: RowMetrics
        /// What decides each folder entry's height, by entry.
        var folderShapes: [SidebarListEntry.ID: Int]
    }

    /// The list's content, which gives assistive technologies its rows in the
    /// order they lie rather than the order the list made their cells in.
    private final class DocumentView: NSView {
        override var isFlipped: Bool { true }

        override func accessibilityChildren() -> [Any]? {
            super.accessibilityChildren()?.sorted { Self.top(of: $0) < Self.top(of: $1) }
        }

        /// How far down the screen `element` begins: screen coordinates run
        /// up, so the higher its top edge, the earlier it comes.
        private static func top(of element: Any) -> CGFloat {
            -((element as? NSAccessibilityElementProtocol)?.accessibilityFrame().maxY ?? 0)
        }
    }

    /// The list's scroll view. Its bar lies over the rows whatever bars the
    /// person chose in System Settings, so a bar that always shows takes no
    /// width from the rows nor cuts off the selected tab's edge.
    ///
    /// It scrolls on the main thread, as the event comes. A scroll view that
    /// scrolls responsively takes every later event of a trackpad gesture
    /// from its first, out of the window's event monitors, and a swipe whose
    /// first event shows no sideways movement, as a Magic Trackpad's or a
    /// Magic Mouse's often does, never reached the Space pager.
    private final class ListScrollView: NSScrollView {
        override class var isCompatibleWithResponsiveScrolling: Bool { false }

        override var scrollerStyle: NSScroller.Style {
            get { .overlay }
            set { super.scrollerStyle = .overlay }
        }
    }

    // MARK: - Static Variables

    /// How far beyond the screen the list keeps rows ready, so a scroll
    /// shows rows already drawn.
    private static let overscan: CGFloat = 320
    /// The height a row is offered while the list measures it, more than any
    /// row takes.
    private static let measuringHeight: CGFloat = 4000
    /// How long after the person last scrolled the list a reveal leaves it
    /// alone.
    private static let personScrollHold: Duration = .milliseconds(600)
    /// How long the list takes to glide to where it scrolls itself.
    private static let glideDuration: TimeInterval = 0.22
    private static let glideKey = "sidebar-list-scroll-glide"

    // MARK: - Variables

    let scrollView: NSScrollView = ListScrollView()
    /// The list's scroll region, which the reorder registry clips its rows
    /// to and offsets them by.
    let regionID = UUID()
    /// Where the scroll region lies in the window, in SwiftUI's global
    /// coordinates, which the SwiftUI side measures.
    var viewportFrame = CGRect.zero {
        didSet {
            guard viewportFrame != oldValue else { return }
            reorder.registerScrollRegion()
            selection.viewportDidMove()
        }
    }
    private(set) var configuration: Configuration?
    let reorder = SidebarListReorder()
    private let document = DocumentView()
    private let wheelScroll = BrowserSidebarWheelScroll()

    // Layout
    private(set) var entries: [SidebarListEntry] = []
    private(set) var entryIndex: [SidebarListEntry.ID: Int] = [:]
    /// Each entry's frame in the document, in entry order.
    private(set) var frames: [CGRect] = []
    private(set) var drag: DragLayout?
    private var heights: [SidebarListEntry.HeightKey: CGFloat] = [:]
    /// What decided each folder entry's height at the latest read.
    private(set) var folderShapes: [SidebarListEntry.ID: Int] = [:]
    private var metrics: RowMetrics?
    /// Measures rows the list does not host.
    private let measurer = NSHostingController<SidebarListRow?>(rootView: nil)
    private var measuredWidth: CGFloat = 0
    private var contentHeight: CGFloat = 0
    /// Entries that came in the latest read, which fade in.
    private var insertedIDs = Set<SidebarListEntry.ID>()

    // Cells
    private var cells: [SidebarListEntry.ID: SidebarListCell<SidebarListRow>] = [:]
    /// Cells of rows that went, fading out where they were.
    private var departing: [SidebarListCell<SidebarListRow>] = []
    /// Cells put away, by the kind of row they last drew.
    private var spare: [SidebarListEntry.ReuseKind: [SidebarListCell<SidebarListRow>]] = [:]
    /// What lies under the last row, which takes drags and right-clicks on
    /// the empty sidebar: the view SwiftUI hosts for it.
    private let backgroundCell = NSView()
    var background: NSView? {
        didSet {
            guard background !== oldValue else { return }
            oldValue?.removeFromSuperview()
            guard let background else { return }
            background.frame = backgroundCell.bounds
            background.autoresizingMask = [.width, .height]
            backgroundCell.addSubview(background)
        }
    }
    /// The drop slot's fill, in the gap a lift opens beside a row the list
    /// stands in place.
    private let gapCell = SidebarListCell<SidebarListHostedView<BrowserSidebarReorderGap>>()
    /// Where the drop slot lies, or nil while no such gap is open.
    private var gapFrame: CGRect?
    /// Where the rows a lift carries wait, unseen, in the drop slot, so a
    /// row that lands there draws in place the moment the lift ends.
    private var carriedFrames: [SidebarListEntry.ID: CGRect] = [:]
    private var gapHide: Task<Void, Never>?

    // Selection
    let selection: SidebarListSelection
    private(set) var showsSeveralSelected = false
    private(set) var shown: SidebarListLead?
    private(set) var pinsShownElsewhere: Set<UUID> = []
    /// The size the list last took the selection into account at.
    private var selectionSize = CGSize.zero

    // Scrolling
    /// Until when a scroll the person made holds the list against reveals.
    private var personScrollDeadline: ContinuousClock.Instant?
    /// Whether the list is scrolling itself, which is not the person's doing.
    private(set) var isScrollingItself = false
    /// How far behind where it has scrolled a wheel's glide draws the list.
    private var wheelTrail: CGFloat = 0
    /// How far behind where it has scrolled the list's own glide draws it.
    private var glideTrail: CGFloat = 0
    private var glideTrailEnd: Task<Void, Never>?
    /// The list's own glide under way: how far it scrolled at once, and how
    /// much of that the glide has still to show a time into it.
    private var clipGlide: (shift: CGFloat, left: (TimeInterval) -> CGFloat)?

    // Updating and input
    private var isTracking = false
    private var trackingGeneration = 0
    private var isResizeScheduled = false
    /// Whether the list is resizing its content, which moves the scroll back
    /// when the content ends above it: the layout places the rows then.
    private var isSizingDocument = false
    private var boundsObserver: NSObjectProtocol?
    private var pressMonitor: Any?
    /// Follows the pointer over the whole list. A row's hosting view passes
    /// its own enters and exits up to the list, so only this area's say the
    /// pointer came to the list or left it.
    private lazy var hoverArea = NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)

    override var isFlipped: Bool { true }

    /// Whether the list hosts every row rather than those near the screen,
    /// as VoiceOver and Switch Control need to reach each one.
    private var hostsEveryRow: Bool {
        guard let environment = configuration?.environment else { return false }
        return environment.accessibilityVoiceOverEnabled || environment.accessibilitySwitchControlEnabled
    }

    /// Where each entry lay before the latest layout.
    private var previousFrames: [SidebarListEntry.ID: CGRect] {
        Dictionary(zip(entries.map(\.id), frames), uniquingKeysWith: { first, _ in first })
    }

    /// Which way a layer's y runs in the document against the document's own.
    private var layerDirection: CGFloat {
        document.convertToLayer(NSPoint(x: 0, y: 1)).y - document.convertToLayer(.zero).y
    }

    /// The entries in order with their frames in the document, for the
    /// registry and for reveals.
    var laidOutEntries: [(entry: SidebarListEntry, frame: CGRect)] {
        Array(zip(entries, frames))
    }

    /// Where the list shows from, which its own glide under way still moves
    /// to where it has scrolled.
    private var shownOrigin: CGFloat {
        let clipView = scrollView.contentView
        let origin = clipView.bounds.origin.y
        guard let glide = clipGlide,
            let elapsed = BrowserStagePiece.elapsed(Self.glideKey, on: clipView.layer, at: CACurrentMediaTime())
        else { return origin }
        return origin - glide.shift * glide.left(elapsed)
    }

    /// Where the list has scrolled to.
    var scrollOrigin: CGFloat { scrollView.contentView.bounds.origin.y }

    /// How far from where it has scrolled the list shows now, while a
    /// wheel's glide or its own is still on the way there.
    var scrollTrail: CGFloat { shownOrigin - scrollOrigin + wheelScroll.shownTrail }

    /// The height of a tab's row at the list's top level, once measured.
    var tabRowHeight: CGFloat? { heights[.tab(depth: 0)] }

    /// Whether the person scrolled the list a moment ago, which a reveal
    /// must not move it against.
    var isMovedByPerson: Bool {
        personScrollDeadline.map { ContinuousClock.now < $0 } ?? false
    }

    // MARK: - Initializers

    /// A list that says on `stage` what its rows and the pinned tiles draw of
    /// the selection.
    init(stage: BrowserSidebarSelectionStage) {
        selection = SidebarListSelection(stage: stage)
        super.init(frame: .zero)
        wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentView.drawsBackground = false
        scrollView.autoresizingMask = [.width, .height]
        scrollView.frame = bounds
        scrollView.documentView = document
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.setAccessibilityLabel(String(localized: "Saved and current tabs"))
        addSubview(scrollView)
        let selector = selection.selector
        selector.frame = bounds
        selector.autoresizingMask = [.width, .height]
        addSubview(selector)
        wheelScroll.overlay = selector
        document.addSubview(backgroundCell)
        gapCell.isHidden = true
        document.addSubview(gapCell)
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: scrollView.contentView, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.didScroll() }
        }
        wheelScroll.onTrailChange = { [weak self] trail, scrolls in
            guard let self else { return }
            wheelTrail = trail
            // A scroll readies the rows itself, as does a layout under way.
            guard !scrolls, !isSizingDocument else { return }
            updateCells()
        }
        reorder.list = self
        selection.list = self
        addTrackingArea(hoverArea)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    isolated deinit {
        if let boundsObserver { NotificationCenter.default.removeObserver(boundsObserver) }
        if let pressMonitor { NSEvent.removeMonitor(pressMonitor) }
    }

    // MARK: - Actions - Picturing

    /// Whether the list is the layout editor's picture of it, which stands
    /// for the list whole: nothing in it answers the pointer.
    var isPicture: Bool {
        configuration?.environment.browserLayoutIsPicture == true
    }

    /// Lets go of the pointer: the list's hover, each row's, and its wheel.
    private func standAsPicture() {
        if trackingAreas.contains(hoverArea) { removeTrackingArea(hoverArea) }
        wheelScroll.detach()
        for cell in cells.values { cell.tracksPointer = false }
        for cell in departing { cell.tracksPointer = false }
        for cell in spare.values.joined() { cell.tracksPointer = false }
        gapCell.tracksPointer = false
    }

    // MARK: - Actions - Configuring

    /// Takes what SwiftUI hands the list and draws its rows from it.
    func update(_ configuration: Configuration) {
        let spaceChanged = self.configuration.map { $0.context.space !== configuration.context.space } ?? false
        let foldChanged =
            self.configuration.map {
                $0.context.alwaysShowsSavedTabs != configuration.context.alwaysShowsSavedTabs
            } ?? false
        let hostedEveryRow = hostsEveryRow
        self.configuration = configuration
        if isPicture { standAsPicture() }
        // Before the rows are laid out, so they register under the Space
        // they belong to.
        reorder.configure()
        if !isTracking {
            isTracking = true
            track(animated: false)
        } else if spaceChanged {
            // Another Space's rows, measured and read afresh.
            heights = [:]
            track(animated: false)
            redrawCells()
        } else if foldChanged {
            // The Space's title came or went, and with it whether its saved
            // tabs fold.
            track(animated: true)
            redrawCells()
        } else {
            // The environment may have changed what every row draws.
            redrawCells()
        }
        if hostsEveryRow != hostedEveryRow { updateCells() }
        selection.restyle(
            SidebarListSelectorStyle(context: configuration.context, environment: configuration.environment),
            always: true)
        // A Space the person turns to takes drops at once.
        reorder.registerZones()
    }

    /// Stops reading the Space and lets every row go.
    func disconnect() {
        reorder.disconnect()
        selection.disconnect()
        wheelScroll.detach()
        isTracking = false
        configuration = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            if !isPicture { wheelScroll.attach(to: scrollView) }
            if pressMonitor == nil {
                pressMonitor = NSEvent.addLocalMonitorForEvents(
                    matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
                ) { [weak self] event in
                    self?.didPress(event)
                    return event
                }
            }
        } else {
            wheelScroll.detach()
            if let pressMonitor { NSEvent.removeMonitor(pressMonitor) }
            pressMonitor = nil
        }
    }

    override func layout() {
        super.layout()
        if abs(measuredWidth - bounds.width) > 0.5 {
            measuredWidth = bounds.width
            heights = [:]
            relayout(from: nil)
            reorder.didLayOut()
        } else if isResizeScheduled {
            relayoutResizedRows()
        } else {
            sizeDocument()
            updateCells()
        }
        // Only another size moves the edges; any other pass leaves a move
        // under way alone.
        guard selectionSize != bounds.size else { return }
        selectionSize = bounds.size
        selection.follow(animated: false)
    }

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return }
        configuration?.tabListHover.isHovering = true
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return }
        configuration?.tabListHover.isHovering = false
    }

    // MARK: - Actions - Reading

    /// Reads the Space's rows, lays them out, and reads them again when
    /// anything they were made from changes.
    private func track(animated: Bool) {
        guard isTracking, let configuration else { return }
        trackingGeneration += 1
        let generation = trackingGeneration
        let snapshot = withObservationTracking {
            Self.read(configuration)
        } onChange: { [weak self] in
            // Observation fires once per read. Gather this turn's changes in
            // one pass, before another click can reach a row that just closed.
            DispatchQueue.main.async {
                guard let self, self.trackingGeneration == generation else { return }
                self.track(animated: true)
            }
        }
        apply(snapshot, animated: animated)
    }

    /// Reads everything the list draws from. Whatever it reads, it observes,
    /// so a value read only to be observed is read here too.
    private static func read(_ configuration: Configuration) -> Snapshot {
        let context = configuration.context
        let entries = SidebarListEntry.entries(of: context)
        let state = configuration.interaction.sidebarReorderState
        // Read so a lift starting or ending, and a reveal the window asks
        // for, reach the list.
        _ = state.isDragging
        _ = configuration.interaction.revealRequest
        var drag: DragLayout?
        if state.picture.isLayoutActive {
            var layout = DragLayout()
            layout.liftedIDs = state.lift?.rowIDs ?? []
            layout.liftOwnerID = state.lift?.item.id
            let assignment = BrowserSpaceRuntimeAssignment(space: context.space)
            var sections = Set<BrowserSidebarReorderSection>()
            for entry in entries {
                guard let section = entry.section, sections.insert(section).inserted else { continue }
                let slot = state.picture.sectionGapSlot(for: section, in: assignment)
                if let anchor = slot.anchor {
                    layout.gaps[section] = DragLayout.Gap(anchor: anchor, height: slot.gapHeight)
                }
            }
            drag = layout
        }
        // The tab the window shows anywhere in the list, folders included, or
        // pinned above it.
        let space = context.space
        let shown = context.window.shownTabID(in: space.id).flatMap { space.shownTab($0) }
            .map { SidebarListLead($0, in: space) }
        let pinsShownElsewhere = Set(
            space.shownPins.map(\.id).filter { $0 != shown?.id && context.shows($0) })
        let appearance = BrowserDeviceAppearanceStore.shared
        let metrics = RowMetrics(
            tabScale: appearance.tabSize, hasBorders: appearance.tabs.borders.bordersEveryTab,
            density: BrowserSidebarDensity.current)
        return Snapshot(
            entries: entries, showsSeveral: showsSeveral(besides: shown, context), shown: shown,
            pinsShownElsewhere: pinsShownElsewhere,
            selectorStyle: SidebarListSelectorStyle(context: context, environment: configuration.environment),
            drag: drag, metrics: metrics,
            folderShapes: folderShapes(of: entries, configuration))
    }

    /// Whether a row besides that of `shown` shows as selected, as a Space the
    /// window does not show may have the Space manager draw a split's rows.
    /// Anywhere else only `shown` does: a window shows one tab in each Space,
    /// and only a pin, which lies above the list, shows in another's.
    private static func showsSeveral(besides shown: SidebarListLead?, _ context: BrowserSidebarListContext) -> Bool {
        guard context.actsAsShown, context.window.shownSpaceID != context.space.id else { return false }
        let shownRow = shown.flatMap { $0.isPin ? nil : $0 }
        return context.browser.selectedTabID(in: context.space.id) != shownRow?.id || shownRow?.isSplitMember == true
    }

    private func apply(_ snapshot: Snapshot, animated: Bool) {
        if snapshot.metrics != metrics {
            metrics = snapshot.metrics
            heights = [:]
        }
        let dragChanged = snapshot.drag != drag
        var previous = animated ? previousFrames : nil
        // The rows a lift carried that left the list, as into a folder or
        // another Space, leave unseen, as they showed while carried.
        if let carrying = drag, snapshot.drag == nil {
            let staying = Set(snapshot.entries.map(\.id))
            for entry in entries where entry.isCarried(by: carrying) && !staying.contains(entry.id) {
                guard let cell = cells.removeValue(forKey: entry.id) else { continue }
                recycle(cell)
            }
        }
        // The rows a lift carried that landed glide on from the slot they
        // waited in, not from where the lift took them, past the rows between.
        if snapshot.drag == nil {
            for (id, waited) in carriedFrames where previous?[id] != nil { previous?[id] = waited }
        }
        let oldIDs = Set(entries.map(\.id))
        // An entry hands its view values the view does not observe, as a
        // split hands its members.
        let changedIDs = snapshot.entries.compactMap { entry in
            entryIndex[entry.id].flatMap { entries[$0].content != entry.content ? entry.id : nil }
        }
        insertedIDs = animated && !oldIDs.isEmpty ? Set(snapshot.entries.map(\.id)).subtracting(oldIDs) : []
        // A moving selection reads its row's width. Keep the old index and
        // frames together until it has read them.
        selection.restyle(snapshot.selectorStyle)
        entries = snapshot.entries
        entryIndex = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($0.element.id, $0.offset) })
        // As tall as it now draws, as a split that gained a member.
        for id in changedIDs {
            if let index = entryIndex[id] { heights[entries[index].heightKey] = nil }
        }
        // A folder or a split that comes back, as Undo brings one, is no
        // longer as tall as it was when it left, and its row may have said so
        // while the list did not hold it.
        for entry in entries where entry.tracksSize && !oldIDs.contains(entry.id) { heights[entry.heightKey] = nil }
        remeasureFolders(shapedAs: snapshot.folderShapes)
        let severalChanged = snapshot.showsSeveral != showsSeveralSelected
        drag = snapshot.drag
        showsSeveralSelected = snapshot.showsSeveral
        shown = snapshot.shown
        pinsShownElsewhere = snapshot.pinsShownElsewhere
        let spring: Spring = dragChanged || drag != nil ? CrestMotion.dragReorderSpring : CrestMotion.collectionSpring
        relayout(from: previous, along: spring)
        // A row whose content changed draws again, and every row once each
        // draws its own selection or stops.
        if severalChanged { redrawCells() } else { redraw(changedIDs) }
        reorder.didLayOut()
    }

    // MARK: - Actions - Layout

    /// Stacks the entries at their heights and moves every hosted row to
    /// where it now lies, gliding it from where it lay in `previous` when
    /// the change animates.
    private func relayout(
        from previous: [SidebarListEntry.ID: CGRect]?, along spring: Spring = CrestMotion.collectionSpring
    ) {
        guard let configuration else { return }
        let width = bounds.width
        guard width > 0 else { return }
        var frames: [CGRect] = []
        frames.reserveCapacity(entries.count)
        var gap: CGRect?
        var y: CGFloat = 0
        for entry in entries {
            y += entry.spacingBefore
            let room = drag.map { entry.gapRoom(in: $0) } ?? SidebarListEntry.GapRoom()
            if room.above > 0 { gap = CGRect(x: 0, y: y, width: width, height: room.above) }
            y += room.above
            let height = height(of: entry, width: width, configuration: configuration) + room.within
            frames.append(CGRect(x: 0, y: y, width: width, height: height))
            if drag.map({ entry.isCarried(by: $0) }) != true { y += height }
            if room.below > 0 { gap = CGRect(x: 0, y: y, width: width, height: room.below) }
            y += room.below
        }
        self.frames = frames
        contentHeight = y
        carriedFrames = [:]
        if let drag, let gap {
            var top = gap.minY
            for (index, entry) in entries.enumerated() where entry.isCarried(by: drag) {
                carriedFrames[entry.id] = CGRect(x: 0, y: top, width: width, height: frames[index].height)
                top += frames[index].height
            }
        }
        let clipView = scrollView.contentView
        let scrolledFrom = clipView.bounds.origin.y
        // Rows wholly above those in view that took another height, as a
        // folder out of view does, leave the rows in view where they show.
        let anchoring = drag == nil ? previous.map { heightChange(above: scrolledFrom, since: $0) } ?? 0 : 0
        isSizingDocument = true
        sizeDocument()
        if abs(anchoring) > 0.5 {
            let maximum = max(0, document.bounds.height - clipView.bounds.height)
            moveClip(to: min(max(0, scrolledFrom + anchoring), maximum))
        }
        isSizingDocument = false

        let reduceMotion = configuration.environment.accessibilityReduceMotion
        let animates = previous != nil && !reduceMotion && window != nil
        let step = BrowserStagePiece.frameStep(on: window?.screen)
        // Content that now ends above where the list was scrolled moved the
        // list back, which glides with the rows rather than jumping, as the
        // list follows the rows in view when rows above them change.
        let scrolledBack = clipView.bounds.origin.y - scrolledFrom
        if animates, abs(scrolledBack) > 0.5 { glideClip(by: scrolledBack, along: spring, step: step) }
        // Rows that went fade out where they showed, under the rows that
        // glide up over where they lay.
        for (id, cell) in cells where entryIndex[id] == nil {
            cells[id] = nil
            let below = animates ? previous.flatMap { rowTop(below: cell.frame.maxY, in: $0) } : nil
            depart(cell, animated: animates, under: below, along: spring, step: step)
        }
        updateCells(oldFrames: animates ? previous : nil, along: spring, step: step)
        updateGap(to: gap, animated: animates, along: spring, step: step)
        selectionSize = bounds.size
        selection.follow(animated: animates)
    }

    /// How much the rows that lay wholly above `top` in `previous` changed
    /// in height since.
    private func heightChange(above top: CGFloat, since previous: [SidebarListEntry.ID: CGRect]) -> CGFloat {
        var change: CGFloat = 0
        for (index, entry) in entries.enumerated() {
            guard let old = previous[entry.id], old.maxY <= top + 0.5 else { continue }
            change += frames[index].height - old.height
        }
        return change
    }

    private func sizeDocument() {
        let viewport = scrollView.contentSize
        let size = CGSize(width: max(0, bounds.width), height: max(contentHeight, viewport.height))
        if document.frame.size != size { document.setFrameSize(size) }
        backgroundCell.frame = CGRect(
            x: 0, y: contentHeight, width: size.width, height: max(0, size.height - contentHeight))
    }

    private func height(of entry: SidebarListEntry, width: CGFloat, configuration: Configuration) -> CGFloat {
        if case .band(let height) = entry.content { return height }
        let key = entry.heightKey
        if let height = heights[key] { return height }
        let height = measure(entry, width: width, configuration: configuration)
        heights[key] = height
        return height
    }

    /// What decides each folder entry's height among `entries`, by entry.
    private static func folderShapes(
        of entries: [SidebarListEntry], _ configuration: Configuration
    ) -> [SidebarListEntry.ID: Int] {
        var shapes: [SidebarListEntry.ID: Int] = [:]
        for entry in entries {
            shapes[entry.id] = entry.folderShape(
                in: configuration.context.space, interaction: configuration.interaction)
        }
        return shapes
    }

    /// Measures again each folder whose shape changed out of view, where
    /// no row reports how tall it now draws.
    private func remeasureFolders(shapedAs shapes: [SidebarListEntry.ID: Int]) {
        for (id, shape) in shapes where cells[id] == nil && folderShapes[id].map({ $0 != shape }) == true {
            if let index = entryIndex[id] { heights[entries[index].heightKey] = nil }
        }
        folderShapes = shapes
    }

    private func measure(_ entry: SidebarListEntry, width: CGFloat, configuration: Configuration) -> CGFloat {
        measurer.rootView = row(for: entry, at: 0, configuration, isMeasuring: true)
        let size = measurer.sizeThatFits(in: CGSize(width: width, height: Self.measuringHeight))
        measurer.rootView = nil
        return max(1, size.height.rounded(.up))
    }

    /// A folder, a split or the seam drew itself at `height`, as one does
    /// when it opens or makes room for a lift.
    func rowDidResize(_ id: SidebarListEntry.ID, to height: CGFloat) {
        guard let index = entryIndex[id] else { return }
        let key = entries[index].heightKey
        let height = max(1, height.rounded(.up))
        guard abs((heights[key] ?? 0) - height) > 0.5 else { return }
        heights[key] = height
        guard !isResizeScheduled else { return }
        isResizeScheduled = true
        // Out of SwiftUI's layout, and once for every row that changed: in
        // the window's layout pass SwiftUI draws the change in, so the rows
        // start moving in the frame the row starts changing, or else on the
        // next turn.
        needsLayout = true
        DispatchQueue.main.async { [weak self] in self?.relayoutResizedRows() }
    }

    /// Lays the rows out again around the rows that took another height,
    /// and the folders out of view that changed with them.
    private func relayoutResizedRows() {
        guard isResizeScheduled else { return }
        isResizeScheduled = false
        if let configuration { remeasureFolders(shapedAs: Self.folderShapes(of: entries, configuration)) }
        relayout(from: previousFrames, along: CrestMotion.disclosureSpring)
        reorder.didLayOut()
    }

    // MARK: - Actions - Hosting

    /// Hosts the rows in and near the visible part of the list, or every row
    /// when assistive technologies need them, lets go of the rest, and
    /// glides each row that moved from `oldFrames`.
    private func updateCells(
        oldFrames: [SidebarListEntry.ID: CGRect]? = nil, along spring: Spring = CrestMotion.collectionSpring,
        step: TimeInterval = 0
    ) {
        guard let configuration, !frames.isEmpty else { return }
        let visible = scrollView.documentVisibleRect
        let trailAbove = min(0, wheelTrail, glideTrail)
        let trailBelow = max(0, wheelTrail, glideTrail)
        let hostsEveryRow = hostsEveryRow
        let band =
            hostsEveryRow
            ? CGRect.infinite
            : CGRect(
                x: 0, y: visible.minY - Self.overscan + trailAbove, width: visible.width,
                height: visible.height + Self.overscan * 2 - trailAbove + trailBelow)
        var wanted = Set<SidebarListEntry.ID>()
        let liftOwner = drag?.liftOwnerID
        // Rows at rest lie in order and never overlap, as a lift's can, so a
        // scroll reads only those in the band.
        let readsOnlyBand = oldFrames == nil && drag == nil && !hostsEveryRow
        for index in (readsOnlyBand ? firstIndex(reaching: band.minY) : 0)..<frames.count {
            let frame = frames[index]
            if readsOnlyBand, frame.minY > band.maxY { break }
            let entry = entries[index]
            // The row a lift began on keeps its view, which holds the drag.
            let holdsDrag = liftOwner != nil && entry.item?.id == liftOwner
            let wasShown = oldFrames?[entry.id].map { $0.intersects(band) } ?? false
            guard frame.maxY >= band.minY && frame.minY <= band.maxY || holdsDrag || wasShown else { continue }
            wanted.insert(entry.id)
        }
        // While the rows stay put, a tab that leaves hands its cell straight
        // to one that comes, without hiding the cell in between. A press may
        // still hold the row it began on, so it hides as it leaves.
        let handsOver = readsOnlyBand && NSEvent.pressedMouseButtons == 0
        let hiddenTabs = spare[.tab]?.count ?? 0
        for (id, cell) in cells where !wanted.contains(id) {
            cells[id] = nil
            recycle(cell, handsOver: handsOver)
        }
        let direction = layerDirection
        for id in wanted {
            guard let index = entryIndex[id] else { continue }
            let entry = entries[index]
            let frame = carriedFrames[id] ?? frames[index]
            if let cell = cells[id] {
                let old = cell.frame
                if oldFrames != nil {
                    cell.resize(to: frame.height, along: spring, step: step)
                } else if old.height != frame.height {
                    cell.settleResize()
                }
                guard old != frame else { continue }
                cell.frame = frame
                if old.minY != frame.minY {
                    cell.show(row(for: entry, at: frame.minY, configuration), for: id)
                }
                if oldFrames != nil {
                    cell.glide(
                        from: CGSize(width: old.minX - frame.minX, height: old.minY - frame.minY), along: spring,
                        step: step, direction: direction)
                } else {
                    cell.settleGlide()
                }
                continue
            }
            let cell = dequeueCell(for: entry)
            cell.reuseKind = entry.reuseKind
            cell.layer?.zPosition = Self.depth(isSelected: id == selection.entryID)
            cell.frame = frame
            cell.show(row(for: entry, at: frame.minY, configuration), for: id)
            cells[id] = cell
            guard let oldFrames else { continue }
            if let old = oldFrames[id], old != frame {
                // From where the row lay before.
                cell.glide(
                    from: CGSize(width: old.minX - frame.minX, height: old.minY - frame.minY), along: spring,
                    step: step, direction: direction)
            } else if insertedIDs.contains(id) {
                // Shown down to the rows that glide on to make room for it.
                if let below = rowTop(after: index, in: oldFrames) {
                    cell.moveFoot(
                        from: below.from - frame.minY, to: below.to - frame.minY, height: frame.height,
                        along: spring, step: step)
                }
                cell.fade(from: 0, to: 1, along: spring, step: step)
            }
        }
        guard handsOver, let left = spare[.tab] else { return }
        // The pool hands out the most recently added cells first.
        for cell in left.dropFirst(hiddenTabs) where !cell.isHidden { cell.isHidden = true }
    }

    /// The index of the first row that ends at or below `y`, or the number of
    /// rows when none does, while the rows lie in order.
    private func firstIndex(reaching y: CGFloat) -> Int {
        var low = 0
        var high = frames.count
        while low < high {
            let middle = (low + high) / 2
            if frames[middle].maxY < y { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Where the top of the first row after the entry at `index` that lay in
    /// `oldFrames` lay there and lies now.
    private func rowTop(
        after index: Int, in oldFrames: [SidebarListEntry.ID: CGRect]
    ) -> (from: CGFloat, to: CGFloat)? {
        for next in frames.indices.dropFirst(index + 1) {
            if let old = oldFrames[entries[next].id] { return (old.minY, frames[next].minY) }
        }
        return nil
    }

    /// Where the top of the row that lay first at or below `y` in
    /// `oldFrames`, and still lies in the list, lay there and lies now.
    private func rowTop(
        below y: CGFloat, in oldFrames: [SidebarListEntry.ID: CGRect]
    ) -> (from: CGFloat, to: CGFloat)? {
        var below: (from: CGFloat, to: CGFloat)?
        for (index, entry) in entries.enumerated() {
            guard let old = oldFrames[entry.id], old.minY >= y - 0.5, old.minY < below?.from ?? .infinity else {
                continue
            }
            below = (old.minY, frames[index].minY)
        }
        return below
    }

    /// Draws again the hosted rows of `ids`.
    private func redraw(_ ids: [SidebarListEntry.ID]) {
        guard let configuration else { return }
        for id in ids {
            guard let cell = cells[id], let index = entryIndex[id] else { continue }
            cell.show(row(for: entries[index], at: frames[index].minY, configuration), for: id)
        }
    }

    /// Draws again every hosted row and the drop slot, as a change of the
    /// environment they draw with asks.
    private func redrawCells() {
        guard let configuration else { return }
        for (id, cell) in cells {
            guard let index = entryIndex[id] else { continue }
            cell.show(row(for: entries[index], at: frames[index].minY, configuration), for: id)
        }
        if let gapFrame { gapCell.show(gapView(height: gapFrame.height, configuration)) }
    }

    /// Lays the cell that holds the selection under the rest, whose labels the
    /// selected row's glow would otherwise lie over.
    func lowerSelectedRow() {
        for (id, cell) in cells { cell.layer?.zPosition = Self.depth(isSelected: id == selection.entryID) }
    }

    /// How far in front of the rest a cell draws.
    private static func depth(isSelected: Bool) -> CGFloat { isSelected ? -1 : 0 }

    /// Whether the list draws the entry `id` now.
    func hosts(_ id: SidebarListEntry.ID) -> Bool { cells[id] != nil }

    /// Whether the entry `id` still shows away from where it lies, as the
    /// list scrolls or the rows move.
    func isMoving(_ id: SidebarListEntry.ID) -> Bool {
        let offset = cells[id]?.shownOffset(at: CACurrentMediaTime()).height ?? 0
        return abs(scrollTrail) > 0.5 || abs(offset) > 0.5
    }

    private func dequeueCell(for entry: SidebarListEntry) -> SidebarListCell<SidebarListRow> {
        let cell = spare[entry.reuseKind]?.popLast() ?? SidebarListCell(drawsRow: true)
        cell.tracksPointer = !isPicture
        if cell.superview == nil { document.addSubview(cell) }
        cell.isHidden = false
        return cell
    }

    /// Puts `cell` away for the next row of its kind, hidden, unless the
    /// update under way `handsOver` a tab's cell and hides it if no tab takes
    /// it. A cell that holds the keyboard's focus always hides, which gives
    /// the focus up and so ends a rename in it.
    ///
    /// A folder's or split's cell goes for good instead: put away, it would
    /// still draw the rows inside it, whose places would go on taking the
    /// presses meant for whatever row lies there next.
    private func recycle(_ cell: SidebarListCell<SidebarListRow>, handsOver: Bool = false) {
        let kind = cell.entryID.flatMap { entryIndex[$0] }.map { entries[$0].reuseKind } ?? cell.reuseKind
        guard kind != .folder, kind != .split else {
            cell.removeFromSuperview()
            return
        }
        let staysShown =
            handsOver && kind == .tab && (window?.firstResponder as? NSView)?.isDescendant(of: cell) != true
        cell.stow(hides: !staysShown)
        cell.reuseKind = kind
        spare[kind, default: []].append(cell)
    }

    /// Fades `cell` out where it lies when `animated`, shown only down to the
    /// top of the row `below` it as that glides, or else lets go of it.
    private func depart(
        _ cell: SidebarListCell<SidebarListRow>, animated: Bool, under below: (from: CGFloat, to: CGFloat)?,
        along spring: Spring, step: TimeInterval
    ) {
        guard animated else {
            recycle(cell)
            return
        }
        departing.append(cell)
        cell.settle()
        if let below {
            cell.moveFoot(
                from: below.from - cell.frame.minY, to: below.to - cell.frame.minY, height: cell.frame.height,
                along: spring, step: step)
        }
        cell.fade(from: 1, to: 0, along: spring, step: step)
        let duration = spring.settlingDuration
        Task { @MainActor [weak self, weak cell] in
            try? await Task.sleep(for: .seconds(duration))
            guard let self, let cell, let index = departing.firstIndex(where: { $0 === cell }) else { return }
            departing.remove(at: index)
            recycle(cell)
        }
    }

    // MARK: - Actions - Drop Slot

    /// Fills the gap a lift opens beside a row the list stands in place, as
    /// the drop slot: fading it in as the gap opens, gliding it as the gap
    /// moves with the rows around it, and fading it out as the gap closes.
    /// A folder, a split and an empty section's band fill their own.
    private func updateGap(to frame: CGRect?, animated: Bool, along spring: Spring, step: TimeInterval) {
        guard let configuration else { return }
        gapHide?.cancel()
        gapHide = nil
        let shown = gapFrame
        gapFrame = frame
        guard let frame else {
            guard shown != nil else { return }
            guard animated else { return hideGap() }
            gapCell.fade(from: 1, to: 0, along: spring, step: step)
            let duration = spring.settlingDuration
            gapHide = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard let self, !Task.isCancelled else { return }
                hideGap()
            }
            return
        }
        if gapCell.isHidden || shown?.height != frame.height {
            gapCell.show(gapView(height: frame.height, configuration))
        }
        gapCell.isHidden = false
        gapCell.frame = frame
        guard animated else {
            gapCell.settle()
            gapCell.layer?.opacity = 1
            return
        }
        if let shown {
            // A slot that stays where it was glides on as it was.
            guard shown.minY != frame.minY else { return }
            gapCell.glide(
                from: CGSize(width: 0, height: shown.minY - frame.minY), along: spring, step: step,
                direction: layerDirection)
        } else {
            gapCell.fade(from: 0, to: 1, along: spring, step: step)
        }
    }

    private func hideGap() {
        gapCell.settle()
        gapCell.isHidden = true
    }

    // MARK: - Actions - Scrolling

    private func didScroll() {
        if isSizingDocument {
            reorder.didScroll()
            return
        }
        if !isScrollingItself { personScrollDeadline = ContinuousClock.now + Self.personScrollHold }
        updateCells()
        reorder.didScroll()
        selection.listDidScroll()
    }

    /// Scrolls the list to `offset`, gliding there on the render server when
    /// `animates`, easing in and out. A glide further than a screen shows only
    /// the last of the way, so the list never draws all the rows between.
    func scroll(to offset: CGFloat, animates: Bool) {
        let clipView = scrollView.contentView
        let maximum = max(0, document.bounds.height - clipView.bounds.height)
        let target = min(max(0, offset), maximum)
        let shown = shownOrigin
        guard abs(target - clipView.bounds.origin.y) > 0.5 else { return }
        guard animates, let layer = clipView.layer else {
            moveClip(to: target)
            return
        }
        let isFar = abs(target - shown) > max(clipView.bounds.height, Self.overscan)
        let start = isFar ? target + (shown < target ? -Self.overscan : Self.overscan) : shown
        // The rows the glide starts from stay drawn until it ends. The last
        // of a long way passes only rows the overscan already draws.
        holdGlideTrail(isFar ? 0 : start - target, for: Self.glideDuration)
        moveClip(to: target)
        let direction = clipView.convertToLayer(NSPoint(x: 0, y: 1)).y - clipView.convertToLayer(.zero).y
        let step = BrowserStagePiece.frameStep(on: window?.screen)
        let left: (TimeInterval) -> CGFloat = { time in
            let progress = min(1, max(0, time / Self.glideDuration))
            let eased = progress < 0.5 ? 4 * progress * progress * progress : 1 - pow(-2 * progress + 2, 3) / 2
            return CGFloat(1 - eased)
        }
        let animation = BrowserStagePiece.motion(
            "sublayerTransform.translation.y", on: layer, lasting: Self.glideDuration, step: step
        ) {
            NSNumber(value: Double((target - start) * direction * left($0)))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.glideKey)
        clipGlide = (target - start, left)
    }

    /// Shows the list where it was before it moved by `shift`, and glides it
    /// to where it is along `spring`.
    private func glideClip(by shift: CGFloat, along spring: Spring, step: TimeInterval) {
        let clipView = scrollView.contentView
        guard let layer = clipView.layer else { return }
        holdGlideTrail(-shift, for: spring.settlingDuration)
        let direction = clipView.convertToLayer(NSPoint(x: 0, y: 1)).y - clipView.convertToLayer(.zero).y
        let left: (TimeInterval) -> CGFloat = { 1 - spring.value(target: CGFloat(1), time: $0) }
        let animation = BrowserStagePiece.motion(
            "sublayerTransform.translation.y", on: layer, lasting: spring.settlingDuration, step: step
        ) {
            NSNumber(value: Double(shift * direction * left($0)))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.glideKey)
        clipGlide = (shift, left)
    }

    /// Ends the list's own glide where it shows, so a press lands on the row
    /// drawn under the pointer rather than the row the glide is headed for.
    private func settleClipGlide() {
        guard clipGlide != nil else { return }
        let shown = shownOrigin
        clipGlide = nil
        let clipView = scrollView.contentView
        guard let layer = clipView.layer, layer.animation(forKey: Self.glideKey) != nil else { return }
        layer.removeAnimation(forKey: Self.glideKey)
        glideTrailEnd?.cancel()
        glideTrail = 0
        let maximum = max(0, document.bounds.height - clipView.bounds.height)
        let scale = window?.backingScaleFactor ?? 1
        let target = min(max(0, (shown * scale).rounded() / scale), maximum)
        if abs(target - clipView.bounds.origin.y) > 0.25 { moveClip(to: target) } else { updateCells() }
        // The press's own work, such as showing the tab it selects, can hold
        // the window's next frame. The list stops on screen now.
        CATransaction.flush()
    }

    /// Moves the list by `step` at once, as a lift held at an edge asks,
    /// and answers whether it moved.
    func scroll(by step: CGFloat) -> Bool {
        let clipView = scrollView.contentView
        let maximum = max(0, document.bounds.height - clipView.bounds.height)
        let start = clipView.bounds.origin.y
        let target = min(max(start + step, 0), maximum)
        guard step != 0, target != start else { return false }
        moveClip(to: target)
        return true
    }

    private func moveClip(to y: CGFloat) {
        let clipView = scrollView.contentView
        isScrollingItself = true
        defer { isScrollingItself = false }
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: y))
        scrollView.reflectScrolledClipView(clipView)
    }

    /// Keeps the rows `trail` behind where the list scrolled to hosted for
    /// `duration`, while the list's own glide still shows them.
    private func holdGlideTrail(_ trail: CGFloat, for duration: TimeInterval) {
        glideTrailEnd?.cancel()
        glideTrail = trail
        glideTrailEnd = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard let self, !Task.isCancelled else { return }
            glideTrail = 0
            updateCells()
        }
    }

    // MARK: - Actions - Pressing

    /// A press anywhere over the list lands on the row drawn under the
    /// pointer, and a left press gives up address focus, which on this shell
    /// stays until something takes it away.
    private func didPress(_ event: NSEvent) {
        guard !isPicture, event.window === window, window != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        settleClipGlide()
        guard event.type == .leftMouseDown else { return }
        BrowserAddressFocusDismissal.dismiss()
    }
}
