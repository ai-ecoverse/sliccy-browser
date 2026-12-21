import AppKit
import QuartzCore
import SwiftUI

/// The native view behind ``BrowserSpaceManagerStage``: the Space manager's
/// ground, its canvas, its board of cards with a Space's settings beside them,
/// and its bar, each a piece that Core Animation moves.
///
/// SwiftUI draws what each piece holds, in a hosting view of its own: a card
/// is the Space's page of the sidebar, laid out once where the card lies. The
/// crossfade, the cards' deal, a card moving to the first place for its
/// settings as the others drop away, and the cards making room for one carried
/// along the board all play on the pieces' layers at the display's full rate,
/// drawn from the stage's own springs, so SwiftUI lays out and draws nothing
/// while they play. The board scrolls in a native scroll view.
@MainActor
final class BrowserSpaceManagerStageView: NSView {
    // MARK: - Types

    typealias CardPiece = BrowserStageHostedPiece<BrowserSpaceBoardCardRoot>
    typealias TrayPiece = BrowserStageHostedPiece<BrowserSpaceBoardTrayRoot>
    typealias NewSpacePiece = BrowserStageHostedPiece<BrowserSpaceBoardNewSpaceCardRoot>
    typealias SettingsPiece = BrowserStageHostedPiece<BrowserSpaceManagerOutset<BrowserSpaceManagerSettings>>
    typealias BarPiece = BrowserStageHostedPiece<BrowserSpaceManagerBar>
    typealias CanvasPiece = BrowserStageHostedPiece<BrowserSpaceManagerCanvas>

    /// The board's scroll view, which scrolls only while the board lets it.
    /// Its scroller lies over the cards' foot whatever scrollers the person
    /// chose, so the cards keep their height as the board comes to overflow.
    private final class BoardScrollView: NSScrollView {
        var isScrollEnabled = true

        override var scrollerStyle: NSScroller.Style {
            get { .overlay }
            set { super.scrollerStyle = .overlay }
        }

        override func scrollWheel(with event: NSEvent) {
            guard isScrollEnabled else { return }
            super.scrollWheel(with: event)
        }
    }

    /// What the board scrolls: its cards, over ground that moves the window.
    private final class Strip: NSView {
        override var isFlipped: Bool { true }
    }

    /// What the board read from its drag as it laid the cards out.
    private struct DragReading {
        /// The order the Spaces would take, while a card is carried.
        let order: [UUID]?
        let carry: BrowserSpaceBoardDrag.Carry?
        /// The primary of the group the carried card would join.
        let joining: UUID?
        /// How far each carried card stands from its place, toward the
        /// board's end.
        let offsets: [UUID: CGFloat]
    }

    /// What the cards lie in: a change moves them at once.
    private struct Room: Equatable {
        let viewport: CGSize
        let cardWidth: CGFloat
        let isRightToLeft: Bool
    }

    /// What the cards' shared context was made for.
    private struct ContextKey: Equatable {
        let cardSize: CGSize
        let isEditing: Bool
        let groups: [[UUID]]
        let spaces: [ObjectIdentifier]
    }

    // MARK: - Static Variables

    /// How far a card's hosting view stands out past it, room for its shadow.
    private static var shadowOutset: CGFloat { 48 }
    /// Where a carried card, and one settling after it was let go, stacks:
    /// above every card lying in its place.
    private static var carriedZPosition: CGFloat { 1000 }

    // MARK: - Variables

    let drag: BrowserSpaceBoardDrag
    /// What the cards read.
    let deck: BrowserSpaceBoardDeck
    /// Whether the Space manager keeps out of the pointer's and VoiceOver's
    /// way, as it does under the command palette.
    var isInert: @MainActor () -> Bool = { false }
    /// What every card draws its Space with, for cards of a size, while a
    /// Space's settings show or not.
    var makeContext: (@MainActor (CGSize, Bool) -> BrowserSpaceBoardContext)?
    /// A Space's page of Settings beside its card.
    var makeSettings: (@MainActor (SpaceModel) -> BrowserSpaceManagerSettings)?
    /// Puts the window's own view out of sight, once the canvas covers it.
    var finishCovering: @MainActor () -> Void = {}
    /// Takes the Space manager from the window, once it has gone.
    var finishDismissing: @MainActor () -> Void = {}
    /// Closes what the Space manager opened last, on Escape.
    var close: () -> Void {
        get { keys.close }
        set { keys.close = newValue }
    }

    private var scene: BrowserSpaceManagerStageScene?
    /// Moves the window wherever nothing of the Space manager covers it.
    private let ground = BrowserStagePiece()
    private let canvas: CanvasPiece
    /// The board under the bar: the cards' scroll view and a Space's
    /// settings, which fade together as the Space manager goes.
    private let board = BrowserStagePiece()
    private let scrollView = BoardScrollView()
    private let strip = Strip()
    /// Reads where the board shows the cards in the window, for the sidebar's
    /// drag and the edge scrolling.
    private let viewportProbe: BrowserShellStageRegionHostingView<BrowserSpaceBoardViewportProbe>
    private var cards: [UUID: CardPiece] = [:]
    /// The groups' cards, each under its primary's card, by primary.
    private var trays: [UUID: TrayPiece] = [:]
    private var newSpaceCard: NewSpacePiece?
    private var settings: SettingsPiece?
    private var settingsSpaceID: UUID?
    /// Whether a Space's settings are to be built on the next turn.
    private var awaitsSettings = false
    /// Pieces fading out, taken away once they settle.
    private var leaving: [BrowserStagePiece] = []
    private let bar: BarPiece
    private let keys = BrowserSpaceManagerKeysView()
    private lazy var wheel = BrowserSpaceBoardWheel(scrollView: scrollView)
    /// Whether the cards are built: a moment after the Space manager starts to
    /// come in, so its canvas starts to fade in at once.
    private var hasCards = false
    /// Whether the cards deal into place the next time they are laid out.
    private var awaitsDeal = false
    private var lastCovers: Bool?
    private var lastEditedID: UUID?
    private var lastRoom: Room?
    private var contextKey: ContextKey?
    /// Cards carried a moment ago, which stay above the others until they lie
    /// in their places.
    private var lifted: Set<UUID> = []
    private var finishTimer: Timer?
    private var edgeScrollTimer: Timer?
    private var scrollObserver: NSObjectProtocol?

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    /// How long one frame of the window's display lasts.
    private var frameStep: TimeInterval {
        1 / Double(max(60, window?.screen?.maximumFramesPerSecond ?? 60))
    }

    private var pieces: [BrowserStagePiece] {
        var pieces: [BrowserStagePiece] = [ground, canvas, board, bar]
        pieces += Array(cards.values) as [BrowserStagePiece]
        pieces += Array(trays.values) as [BrowserStagePiece]
        if let newSpaceCard { pieces.append(newSpaceCard) }
        if let settings { pieces.append(settings) }
        return pieces + leaving
    }

    // MARK: - Initializers

    init(drag: BrowserSpaceBoardDrag, deck: BrowserSpaceBoardDeck, bar: BrowserSpaceManagerBar) {
        self.drag = drag
        self.deck = deck
        canvas = CanvasPiece(BrowserSpaceManagerCanvas())
        self.bar = BarPiece(bar)
        viewportProbe = BrowserShellStageRegionHostingView(
            rootView: BrowserSpaceBoardViewportProbe(drag: drag, id: deck.dropViewportID))
        super.init(frame: .zero)
        let groundSurface = BrowserWindowTitleBarSurfaceView()
        groundSurface.autoresizingMask = [.width, .height]
        ground.addSubview(groundSurface)
        let stripSurface = BrowserWindowTitleBarSurfaceView()
        stripSurface.autoresizingMask = [.width, .height]
        strip.addSubview(stripSurface)
        viewportProbe.sizingOptions = []
        viewportProbe.safeAreaRegions = []
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.verticalScrollElasticity = .none
        scrollView.usesPredominantAxisScrolling = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.documentView = strip
        scrollView.contentView.postsBoundsChangedNotifications = true
        board.addSubview(scrollView)
        board.addSubview(viewportProbe)
        canvas.isAway = true
        canvas.fade(to: 0, at: 0, along: nil)
        self.bar.fade(to: 0, at: 0, along: nil)
        addSubview(ground)
        addSubview(canvas)
        addSubview(board)
        addSubview(self.bar)
        addSubview(keys)
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: scrollView.contentView, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scrolled() }
        }
        wheel.isEnabled = { [weak self] in
            guard let scene = self?.scene else { return false }
            return scene.hidesWindow && scene.editedID == nil
        }
    }

    required init?(coder: NSCoder) { nil }

    isolated deinit {
        finishTimer?.invalidate()
        edgeScrollTimer?.invalidate()
        if let scrollObserver { NotificationCenter.default.removeObserver(scrollObserver) }
    }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard scene?.isPresented == true, !isInert() else { return nil }
        return super.hitTest(point)
    }

    override func accessibilityChildren() -> [Any]? {
        isInert() ? [] : super.accessibilityChildren()
    }

    // MARK: - Actions - Window

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { wheel.stop() } else { wheel.start() }
    }

    /// Lets go of everything the stage holds, as the Space manager goes.
    func stop() {
        wheel.stop()
        keys.stop()
        finishTimer?.invalidate()
        finishTimer = nil
        edgeScrollTimer?.invalidate()
        edgeScrollTimer = nil
        drag.rows.sidebarReorderState.removeSidebarViewport(for: deck.dropViewportID)
    }

    // MARK: - Actions - Content

    /// Gives the bar its view.
    func show(bar content: BrowserSpaceManagerBar) {
        bar.host.rootView = content
    }

    /// Takes what the Space manager shows now, and moves every piece toward
    /// it.
    func update(_ scene: BrowserSpaceManagerStageScene) {
        self.scene = scene
        let identities = scene.spaces.map(ObjectIdentifier.init)
        if deck.spaces.count != identities.count
            || scene.spaces.contains(where: { deck.spaces[$0.id] !== $0 })
        {
            deck.spaces = Dictionary(scene.spaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        scrollView.isScrollEnabled = scene.editedID == nil
        scrollView.hasHorizontalScroller = scene.editedID == nil
        arrange(at: CACurrentMediaTime())
    }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        arrange(at: CACurrentMediaTime())
    }

    /// Lays every piece out at rest and moves it toward how the Space manager
    /// stands, from `time`.
    private func arrange(at time: TimeInterval) {
        guard let scene, bounds.width > 0 else { return }
        let motion = BrowserSpaceManagerStageMotion(pace: scene.pace)
        let barHeight = BrowserChromeLayout.sidebarTitlebarHeight
        ground.lie(at: bounds)
        canvas.lie(at: bounds)
        bar.lie(at: NSRect(x: 0, y: 0, width: bounds.width, height: barHeight))
        board.lie(at: NSRect(x: 0, y: barHeight, width: bounds.width, height: max(0, bounds.height - barHeight)))
        if scrollView.frame != board.bounds { scrollView.frame = board.bounds }
        if viewportProbe.frame != board.bounds { viewportProbe.frame = board.bounds }

        let opens = scene.covers && lastCovers != true
        lastCovers = scene.covers
        canvas.fade(to: scene.covers ? 1 : 0, at: time, along: motion.crossfade)
        bar.fade(to: scene.covers ? 1 : 0, at: time, along: motion.crossfade)
        board.fade(to: scene.showsBoard ? 1 : 0, at: time, along: motion.crossfade)
        ground.isAway = !scene.covers
        board.isAway = !scene.hidesWindow
        if opens { awaitsDeal = true }
        if !hasCards, opens, motion.crossfade != nil {
            // The canvas starts to fade in with this frame; the cards are
            // built on the next turn and dealt from there, while Core
            // Animation already plays the fade.
            DispatchQueue.main.async { [weak self] in self?.buildCards() }
        } else if hasCards || motion.crossfade == nil {
            hasCards = true
            arrangeCards(at: time, motion: motion)
        }
        let step = frameStep
        for piece in pieces { piece.playIfNeeded(from: time, step: step) }
        scheduleFinish()
    }

    /// Builds the cards and lays them out, then deals them in from when they
    /// are ready to show.
    private func buildCards() {
        guard !hasCards, let scene, scene.isPresented else { return }
        hasCards = true
        let motion = BrowserSpaceManagerStageMotion(pace: scene.pace)
        arrangeCards(at: CACurrentMediaTime(), motion: motion, prepares: true)
        strip.layoutSubtreeIfNeeded()
        arrange(at: CACurrentMediaTime())
    }

    /// Lays the cards out in the board's order, and moves each toward where
    /// it stands now: dealt in or out, carried, for a Space's settings, or in
    /// its place. Where `prepares`, it only builds and lays them out.
    private func arrangeCards(at time: TimeInterval, motion: BrowserSpaceManagerStageMotion, prepares: Bool = false) {
        guard let scene else { return }
        let isRightToLeft = scene.isRightToLeft
        let sign: CGFloat = isRightToLeft ? -1 : 1
        let viewport = scrollView.contentSize
        let margin = BrowserSpaceBoardMetrics.margin
        let gap = BrowserSpaceBoardMetrics.gap
        let cardSize = CGSize(width: scene.cardWidth, height: max(0, viewport.height - 2 * margin))
        let stride = cardSize.width + gap
        refreshContext(cardSize: cardSize, isEditing: scene.editedID != nil)
        let reading = readDrag()
        let order = (reading.order ?? scene.spaces.map(\.id)).filter { deck.spaces[$0] != nil }
        let contentWidth = max(viewport.width, CGFloat(order.count + 1) * stride - gap + 2 * margin)
        resizeStrip(to: NSSize(width: contentWidth, height: viewport.height), isRightToLeft: isRightToLeft)
        followEdges(isDragging: reading.carry != nil)

        let room = Room(viewport: viewport, cardWidth: cardSize.width, isRightToLeft: isRightToLeft)
        let reflows = lastRoom != nil && lastRoom != room
        let focusChanges = lastEditedID != scene.editedID
        let deals = awaitsDeal
        if !prepares {
            lastRoom = room
            lastEditedID = scene.editedID
            awaitsDeal = false
        }
        let groups = BrowserSpaceBoardTrays(
            groups: scene.groups, carry: reading.carry, joining: reading.joining, order: order)
        if deck.trays != groups { deck.trays = groups }
        lifted.formUnion(reading.offsets.keys)
        let editedIndex = scene.editedID.flatMap(order.firstIndex(of:))
        let scrolled = scrollView.contentView.bounds.minX
        let deal = BrowserSpaceBoardDealPath(boardWidth: viewport.width, cardWidth: cardSize.width)
        // The first place in view, where a card stands for its settings.
        let firstPlace = isRightToLeft ? scrolled + viewport.width - margin - cardSize.width : scrolled + margin
        let slides = !motion.fades && motion.crossfade != nil

        func place(_ piece: BrowserStagePiece, at index: Int, id: UUID?, isNew: Bool) {
            let lead = margin + CGFloat(index) * stride
            let rest = NSRect(
                x: isRightToLeft ? contentWidth - lead - cardSize.width : lead, y: margin, width: cardSize.width,
                height: cardSize.height)
            // The card a Space's settings show beside lies at the first place
            // in view, where clicks find it; its move there plays from where
            // it showed.
            let isFocused = index == editedIndex && id.map { reading.offsets[$0] == nil } ?? true
            piece.isRightToLeft = isRightToLeft
            piece.lie(at: isFocused ? rest.offsetBy(dx: firstPlace - rest.minX, dy: 0) : rest)
            let dealtOut = CGPoint(x: sign * deal.distance(forCardAt: index), y: 0)
            if isNew {
                if (deals || !scene.covers) && slides {
                    piece.move(to: dealtOut, at: time, along: nil)
                } else if !(deals && !motion.fades) {
                    piece.fade(to: 0, at: time, along: nil)
                }
            }
            guard !prepares else { return }
            var offset = CGPoint.zero
            var opacity = 1.0
            var spring: Spring?
            var delay: TimeInterval = 0
            var isAway = false
            var zPosition = id.map { CGFloat(groups.restingZIndex(of: $0)) } ?? -CGFloat(order.count)
            if let id, let carried = reading.offsets[id] {
                offset = CGPoint(x: sign * carried, y: 0)
            } else if let editedIndex {
                spring = motion.focus
                if index == editedIndex {
                    zPosition = 1
                } else {
                    offset = CGPoint(x: 0, y: viewport.height)
                    opacity = 0
                    isAway = true
                    delay = motion.fallDelay(atDistance: abs(index - editedIndex))
                }
            } else if !scene.covers {
                offset = slides ? dealtOut : .zero
                opacity = motion.fades ? 0 : 1
                spring = motion.crossfade
                isAway = true
            } else if deals {
                spring = motion.deal
                delay = motion.dealDelay(forCardAt: index)
            } else if focusChanges {
                spring = motion.focus
            } else if !reflows {
                spring = motion.collection
            }
            if let id, lifted.contains(id) { zPosition = Self.carriedZPosition }
            piece.isAway = isAway
            piece.layer?.zPosition = zPosition
            piece.move(to: offset, at: time, along: spring, after: delay)
            piece.fade(to: opacity, at: time, along: spring, after: delay)
        }

        var present = Set<UUID>()
        for (index, id) in order.enumerated() {
            present.insert(id)
            let isNew = cards[id] == nil
            let piece = cards[id] ?? makeCard(id)
            place(piece, at: index, id: id, isNew: isNew)
            arrangeTray(
                of: id, in: piece, groups: groups, stride: stride, at: time, motion: motion, isNew: isNew,
                focusChanges: focusChanges)
        }
        let isNew = newSpaceCard == nil
        let newSpace = newSpaceCard ?? makeNewSpaceCard()
        place(newSpace, at: order.count, id: nil, isNew: isNew)
        guard !prepares else { return }
        for (id, piece) in cards where !present.contains(id) {
            cards[id] = nil
            trays[id] = nil
            lifted.remove(id)
            piece.isAway = true
            piece.fade(to: 0, at: time, along: motion.collection)
            leaving.append(piece)
        }
        arrangeSettings(at: time, motion: motion)
    }

    /// Lays the card under a group's cards out behind its primary's card,
    /// standing out past them, while `primaryID` leads a group of more than
    /// one Space.
    private func arrangeTray(
        of primaryID: UUID, in card: CardPiece, groups: BrowserSpaceBoardTrays, stride: CGFloat, at time: TimeInterval,
        motion: BrowserSpaceManagerStageMotion, isNew: Bool, focusChanges: Bool
    ) {
        guard let scene, let members = groups.members(underPrimary: primaryID) else {
            if let tray = trays.removeValue(forKey: primaryID) {
                tray.fade(to: 0, at: time, along: motion.collection)
                leaving.append(tray)
            }
            return
        }
        let padding = BrowserSpaceBoardMetrics.groupTrayPadding
        // Room for one card more than it holds, so SwiftUI draws it growing or
        // shrinking by a card inside its hosting view.
        let width = CGFloat(members + 1) * stride + 2 * padding
        let size = card.frame.size
        let tray = trays[primaryID] ?? makeTray(primaryID, in: card, fadesIn: !isNew, at: time)
        tray.isRightToLeft = scene.isRightToLeft
        tray.lie(
            at: NSRect(
                x: scene.isRightToLeft ? size.width + padding - width : -padding, y: -padding, width: width,
                height: size.height + 2 * padding))
        tray.fade(to: scene.editedID == nil ? 1 : 0, at: time, along: focusChanges ? motion.focus : motion.collection)
    }

    /// Shows a Space's settings beside its card, or lets them fade.
    ///
    /// Settings not built yet are built on the next turn, while the cards
    /// already move for them, and come in from when they are ready: laying
    /// out a page of settings takes longer than a frame.
    private func arrangeSettings(at time: TimeInterval, motion: BrowserSpaceManagerStageMotion) {
        guard let scene, let makeSettings else { return }
        guard let id = scene.editedID, let space = deck.spaces[id] else {
            if let settings {
                settings.isAway = true
                settings.fade(to: 0, at: time, along: motion.gather)
                leaving.append(settings)
                self.settings = nil
                settingsSpaceID = nil
            }
            return
        }
        guard let settings else {
            guard !awaitsSettings else { return }
            awaitsSettings = true
            DispatchQueue.main.async { [weak self] in self?.buildSettings(askedAt: time) }
            return
        }
        if settingsSpaceID != id {
            settings.host.rootView = BrowserSpaceManagerOutset(content: makeSettings(space), outset: Self.shadowOutset)
            settingsSpaceID = id
        }
        settings.lie(at: settingsFrame)
    }

    /// Builds the settings of the Space shown for them and lays them out, then
    /// brings them in from beside its card, as long after they were asked for
    /// at `asked` as they would have waited anyway.
    private func buildSettings(askedAt asked: TimeInterval) {
        awaitsSettings = false
        guard settings == nil, let scene, let id = scene.editedID, let space = deck.spaces[id], let makeSettings
        else { return }
        let outset = Self.shadowOutset
        let piece = SettingsPiece(
            BrowserSpaceManagerOutset(content: makeSettings(space), outset: outset), outset: outset)
        piece.isRightToLeft = scene.isRightToLeft
        board.addSubview(piece, positioned: .above, relativeTo: scrollView)
        piece.lie(at: settingsFrame)
        piece.fade(to: 0, at: 0, along: nil)
        piece.grow(to: CrestMotion.entranceScale, at: 0, along: nil)
        piece.layoutSubtreeIfNeeded()
        settings = piece
        settingsSpaceID = id

        let time = CACurrentMediaTime()
        let spring = BrowserSpaceManagerStageMotion(pace: scene.pace).focus
        let delay = max(0, CrestMotion.spaceManagerSettingsDelay - (time - asked))
        piece.fade(to: 1, at: time, along: spring, after: delay)
        piece.grow(to: 1, at: time, along: spring, after: delay)
        piece.playIfNeeded(from: time, step: frameStep)
        scheduleFinish()
    }

    /// Where a Space's settings lie in the board: beside the board's first
    /// place, where its card stands, to the board's far margin.
    private var settingsFrame: NSRect {
        let isRightToLeft = scene?.isRightToLeft ?? false
        let stride = (scene?.cardWidth ?? 0) + BrowserSpaceBoardMetrics.gap
        let margin = BrowserSpaceBoardMetrics.margin
        let width = max(0, board.bounds.width - stride - 2 * margin)
        return NSRect(
            x: isRightToLeft ? board.bounds.width - margin - stride - width : margin + stride, y: margin,
            width: width, height: max(0, board.bounds.height - 2 * margin))
    }

    // MARK: - Actions - Building

    private func makeCard(_ spaceID: UUID) -> CardPiece {
        let outset = Self.shadowOutset
        let piece = CardPiece(BrowserSpaceBoardCardRoot(spaceID: spaceID, deck: deck, outset: outset), outset: outset)
        strip.addSubview(piece)
        cards[spaceID] = piece
        return piece
    }

    private func makeNewSpaceCard() -> NewSpacePiece {
        let outset = Self.shadowOutset
        let piece = NewSpacePiece(BrowserSpaceBoardNewSpaceCardRoot(deck: deck, outset: outset), outset: outset)
        strip.addSubview(piece)
        newSpaceCard = piece
        return piece
    }

    private func makeTray(_ primaryID: UUID, in card: CardPiece, fadesIn: Bool, at time: TimeInterval) -> TrayPiece {
        let outset = Self.shadowOutset
        let tray = TrayPiece(
            BrowserSpaceBoardTrayRoot(primaryID: primaryID, deck: deck, outset: outset), outset: outset)
        tray.isAway = true
        card.addSubview(tray, positioned: .below, relativeTo: card.host)
        if fadesIn { tray.fade(to: 0, at: time, along: nil) }
        trays[primaryID] = tray
        return tray
    }

    /// Hands the cards what they draw their Spaces with, when what it is
    /// made for changes: a Space's settings showing or going fades the
    /// cards' feet with the cards' own motion.
    private func refreshContext(cardSize: CGSize, isEditing: Bool) {
        guard let scene, let makeContext else { return }
        let key = ContextKey(
            cardSize: cardSize, isEditing: isEditing, groups: scene.groups,
            spaces: scene.spaces.map(ObjectIdentifier.init))
        guard key != contextKey else { return }
        let editingChanges = contextKey.map { $0.isEditing != isEditing } ?? false
        contextKey = key
        let context = makeContext(cardSize, isEditing)
        if editingChanges {
            withAnimation(CrestMotion.spaceManagerFocus) { deck.context = context }
        } else {
            deck.context = context
        }
    }

    /// Reads what the board's drag carries, laying the cards out again when
    /// it changes.
    private func readDrag() -> DragReading {
        withObservationTracking {
            let carry = drag.carry
            var offsets: [UUID: CGFloat] = [:]
            for id in carry?.ids ?? [] { offsets[id] = drag.carriedOffset(of: id) }
            return DragReading(order: drag.spaceOrder, carry: carry, joining: drag.joiningGroup, offsets: offsets)
        } onChange: { [weak self] in
            Task { @MainActor in self?.needsLayout = true }
        }
    }

    // MARK: - Actions - Scrolling

    /// Sizes what the board scrolls, keeping how far it was scrolled from the
    /// board's leading end.
    private func resizeStrip(to size: NSSize, isRightToLeft: Bool) {
        guard strip.frame.size != size else { return }
        let clip = scrollView.contentView
        let wasEmpty = strip.frame.width == 0
        let scrolled = isRightToLeft ? strip.frame.width - clip.bounds.maxX : clip.bounds.minX
        strip.frame = NSRect(origin: .zero, size: size)
        let leading = wasEmpty ? 0 : scrolled
        let x = isRightToLeft ? size.width - clip.bounds.width - leading : leading
        clip.scroll(to: NSPoint(x: min(max(0, size.width - clip.bounds.width), max(0, x)), y: 0))
        scrollView.reflectScrolledClipView(clip)
    }

    /// Tells the board's drag how far the board has scrolled, which carries a
    /// card along with it.
    private func scrolled() {
        drag.scrolled(to: scrollView.contentView.bounds.minX)
    }

    /// Scrolls the board while something carried across it stays near one of
    /// its edges, until it is let go.
    private func followEdges(isDragging: Bool) {
        guard isDragging else {
            edgeScrollTimer?.invalidate()
            edgeScrollTimer = nil
            return
        }
        guard edgeScrollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollAtEdges() }
        }
        RunLoop.main.add(timer, forMode: .common)
        edgeScrollTimer = timer
    }

    /// Scrolls the board toward the edge the carried card stays near, faster
    /// the nearer it is.
    private func scrollAtEdges() {
        let zone = BrowserSpaceBoardMetrics.edgeScrollZone
        let frame = drag.viewport
        let x = drag.location.x
        let depth =
            x < frame.minX + zone
            ? -min(1, (frame.minX + zone - x) / zone)
            : x > frame.maxX - zone ? min(1, (x - frame.maxX + zone) / zone) : 0
        guard depth != 0 else { return }
        let clip = scrollView.contentView
        let end = max(0, strip.frame.width - clip.bounds.width)
        let next = min(end, max(0, clip.bounds.minX + depth * BrowserSpaceBoardMetrics.edgeScrollStep))
        guard next != clip.bounds.minX else { return }
        clip.scroll(to: NSPoint(x: next, y: 0))
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: - Actions - Finishing

    /// Looks again once every piece has settled.
    private func scheduleFinish() {
        finishTimer?.invalidate()
        let now = CACurrentMediaTime()
        let end = pieces.compactMap(\.settlesAt).max() ?? now
        let timer = Timer(timeInterval: max(0, end - now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        finishTimer = timer
    }

    /// Ends the moves that have settled, takes away the pieces that faded
    /// out, and covers the window or leaves it once the crossfade is done.
    private func finish() {
        finishTimer = nil
        guard let scene else { return }
        let now = CACurrentMediaTime()
        for piece in pieces { piece.settle(at: now) }
        leaving.removeAll { piece in
            guard piece.settlesAt == nil else { return false }
            piece.removeFromSuperview()
            return true
        }
        let carried = Set(drag.carry?.ids ?? [])
        let landed = lifted.filter { !carried.contains($0) && cards[$0]?.settlesAt == nil }
        if !landed.isEmpty {
            lifted.subtract(landed)
            needsLayout = true
        }
        if scene.covers, !scene.hidesWindow, canvas.settlesAt == nil {
            finishCovering()
        } else if !scene.covers, scene.isPresented, pieces.allSatisfy({ $0.settlesAt == nil }) {
            finishDismissing()
        }
        if pieces.contains(where: { $0.settlesAt != nil }) { scheduleFinish() }
    }
}
