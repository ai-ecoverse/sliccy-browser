import CoreGraphics
import Foundation
import Observation

/// Runs each lift from its start to its drop for one sidebar surface: a
/// window's sidebar, or the Space manager, which lays out every Space's
/// sidebar page beside the others as a column. The core aims the lift from
/// what the registry measured, at the column the pointer is over, so a lift
/// reorders within its own Space's page and carries across to another's the
/// same way. The picture holds what the core answered, and the landing what
/// happens after the drop. Nothing redraws the sidebar once a lift is over, so
/// every value is stored before it is announced; see
/// `BrowserStoreFirstObservable`.
@Observable
@MainActor
final class BrowserSidebarReorderState {
    // MARK: - Types

    struct Lift: Equatable, Sendable {
        let item: BrowserSidebarReorderItem
        let section: BrowserSidebarReorderSection
        let rowSize: CGSize
        let grabOffset: CGSize
        var previewRows: [BrowserSidebarReorderRow] = []
        /// What the lift carries and where the core would let it land, asked
        /// once as it began; nil for a lift the core could not plan, which
        /// aims nowhere and drops nothing.
        var plan: BrowserSidebarLiftPlan? = nil
        /// The rows the lift carries, worked out once as it began, since
        /// every row asks whether it is one of them each time it renders.
        var rowIDs: Set<BrowserSidebarReorderItemID> = []
        /// The lift as the core carries it, or nil for a lift with no plan.
        var carried: CarryLift? = nil
    }

    /// A lift touch input readied, which begins as the pointer moves.
    private struct StagedLift: Equatable {
        let item: BrowserSidebarReorderItem
        let section: BrowserSidebarReorderSection
        let plan: BrowserSidebarLiftPlan?
    }

    // MARK: - Static Variables

    /// How long a row ignores its own activation after being dropped.
    static let activationSuppression: Duration = .milliseconds(100)

    /// Backstop for a provider query that never starts or completes a native drag.
    static let stagedLiftExpiration = Duration.seconds(30)

    /// How long the pointer holds still before the carry counts it as
    /// resting, and how far it may drift meanwhile.
    private static let restDelay: Duration = .milliseconds(DesignMotion.carryRestMilliseconds)
    private static let restStillness = CGFloat(DesignLayout.carryRestStillness)
    /// How long it pauses over a card, and how far it may drift there.
    private static let cardRestDelay: Duration = .milliseconds(DesignMotion.carryCardRestMilliseconds)
    private static let cardRestStillness = CGFloat(DesignLayout.carryCardRestStillness)

    // MARK: - Variables

    /// The window's measured rows and zones, which its views register with.
    let geometry = BrowserSidebarReorderGeometry()
    /// What the core last answered for the lift, which the views around it
    /// draw.
    let picture = BrowserSidebarCarryPicture()
    /// The lift last let go, on its way to its slot.
    let landing: BrowserSidebarLandingFlight

    private(set) var lift: Lift? {
        get { observed(\.liftStorage, as: \.lift) }
        set { publish(newValue, into: \.liftStorage, as: \.lift) }
    }
    @ObservationIgnored private var liftStorage: Lift?
    // Staging holds the pager still before native input confirms a moving lift.
    private var stagedLift: StagedLift? {
        get { observed(\.stagedLiftStorage, as: \.stagedLift) }
        set { publish(newValue, into: \.stagedLiftStorage, as: \.stagedLift) }
    }
    @ObservationIgnored private var stagedLiftStorage: StagedLift?
    @ObservationIgnored private var stagedLiftExpirationTask: Task<Void, Never>?
    @ObservationIgnored private let stagedLiftExpiration: Duration
    @ObservationIgnored private var sessionGeneration: UInt64 = 0

    /// Updated at 120 Hz during a drag without invalidating SwiftUI views; the
    /// floating preview window and edge autoscroll observe pointer moves
    /// directly via `addPointerObserver`.
    @ObservationIgnored private(set) var pointer: CGPoint = .zero
    @ObservationIgnored private var pointerObservers: [UUID: @MainActor (CGPoint) -> Void] = [:]
    @ObservationIgnored private var restObservers: [UUID: @MainActor (CGPoint) -> Void] = [:]
    @ObservationIgnored private var pointerContinuation:
        (
            session: BrowserDragSessionToken, update: (CGPoint, Bool) -> Void
        )?
    @ObservationIgnored private var lastPointerEvent: (timestamp: TimeInterval, released: Bool)?
    /// Where the pointer began holding still, whether it has rested there,
    /// and the wait until it does.
    @ObservationIgnored private var restAnchor: CGPoint?
    @ObservationIgnored private var rests = false
    @ObservationIgnored private var restTask: Task<Void, Never>?

    private(set) var isSuppressingActivation: Bool {
        get { observed(\.isSuppressingActivationStorage, as: \.isSuppressingActivation) }
        set { publish(newValue, into: \.isSuppressingActivationStorage, as: \.isSuppressingActivation) }
    }
    @ObservationIgnored private var isSuppressingActivationStorage = false
    @ObservationIgnored private var activationSuppressionTask: Task<Void, Never>?
    /// The clock the drag's recovery deadlines wait on.
    @ObservationIgnored private let clock: any Clock<Duration>

    var isDragging: Bool { lift != nil }
    var hasLiftInFlight: Bool { lift != nil || stagedLift != nil }

    var suppressesActivation: Bool {
        isDragging || isSuppressingActivation
    }

    var sessionToken: BrowserDragSessionToken? {
        hasLiftInFlight ? BrowserDragSessionToken(generation: sessionGeneration) : nil
    }

    /// The Space the lift is aimed at: the one whose column the pointer was
    /// last over, or the lift's own.
    private var targetSpace: BrowserSpaceRuntimeAssignment? {
        picture.carry?.aimedSpaceID.flatMap(geometry.space) ?? lift?.item.spaceAssignment
    }

    /// The lift as something other than the sidebar draws it, still carried
    /// or on its way to its slot.
    var liftPreview: BrowserSidebarFloatingLift? {
        if let flying = landing.preview { return flying }
        guard let lift else { return nil }
        let shape = picture.previewShape ?? .row
        let pinned =
            shape == .pinnedTile || lift.section.usesGridOrdering
            ? targetSpace.flatMap(pinnedGeometry(in:)) : nil
        var previewGrid = pinned?.layout
        if shape == .pinnedTile, previewGrid?.insertionIndex == nil { previewGrid?.insertionIndex = 0 }
        let pinnedSize =
            pinned.flatMap { previewGrid?.frame(for: .gap, in: $0.frame)?.size }
            ?? BrowserTabDragPreviewLayout.pinnedSize
        return BrowserSidebarFloatingLift(
            item: lift.item,
            shape: shape,
            progress: shape == .row ? 0 : 1,
            pointer: pointer,
            grabOffset: lift.grabOffset,
            rowWidth: lift.section.usesGridOrdering
                ? pinned?.frame.width ?? BrowserTabDragPreviewLayout.defaultRowWidth
                : max(lift.rowSize.width, 1),
            sourceSize: lift.rowSize,
            previewRows: lift.previewRows,
            pinnedTileSize: pinnedSize,
            sidebarBounds: pinned?.frame,
            contentIndent: geometry.contentIndent(of: lift.section, in: lift.item.spaceAssignment),
            constraintMessage: picture.constraintMessage,
            dropPart: picture.constraintMessage == nil ? picture.tabDropHighlight?.litPart : nil,
            floatingParts: picture.constraintMessage == nil ? picture.floatingTabDrop : nil
        )
    }

    /// Where a lift let go now settles: where the core lands it, or else
    /// the surface it lands on, such as a Space's segment; a lift with no
    /// plan settles back where it stood.
    private var landingFrame: CGRect? {
        guard let lift else { return nil }
        guard let carry = picture.carry else {
            return geometry.frame(ofRow: lift.item.id, in: lift.item.spaceAssignment)
        }
        if let landing = carry.landing { return landing.rect }
        guard let surface = picture.resolvedTarget?.surfaceZone else { return nil }
        return geometry.frame(of: surface, at: pointer)
    }

    // MARK: - Initializers

    init(
        stagedLiftExpiration: Duration = BrowserSidebarReorderState.stagedLiftExpiration,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.stagedLiftExpiration = stagedLiftExpiration
        self.clock = clock
        landing = BrowserSidebarLandingFlight(clock: clock)
        geometry.didMoveUnderLift = { [weak self] contentMoved in self?.didMoveUnderLift(contentMoved: contentMoved) }
    }

    // MARK: - Actions - Following the pointer

    func retainPointerContinuation(
        session: BrowserDragSessionToken, update: @escaping (CGPoint, Bool) -> Void
    ) {
        guard sessionToken == session else { return }
        pointerContinuation = (session, update)
        lastPointerEvent = nil
    }

    func forwardPointerContinuation(at point: CGPoint, released: Bool, eventTimestamp: TimeInterval) {
        guard let continuation = pointerContinuation, continuation.session == sessionToken else { return }
        // Retained Space panes can each observe the same native window event.
        guard lastPointerEvent?.timestamp != eventTimestamp || lastPointerEvent?.released != released else { return }
        lastPointerEvent = (eventTimestamp, released)
        if released { pointerContinuation = nil }
        continuation.update(point, released)
    }

    func addPointerObserver(_ observer: @escaping @MainActor (CGPoint) -> Void) -> UUID {
        let id = UUID()
        pointerObservers[id] = observer
        return id
    }

    func removePointerObserver(_ id: UUID) {
        pointerObservers[id] = nil
    }

    /// Has `observer` told where the pointer is each time it comes to rest
    /// with the lift, once the lift has aimed for it.
    func addRestObserver(_ observer: @escaping @MainActor (CGPoint) -> Void) -> UUID {
        let id = UUID()
        restObservers[id] = observer
        return id
    }

    func removeRestObserver(_ id: UUID) {
        restObservers[id] = nil
    }

    private func notifyPointerObservers() {
        let current = pointer
        for observer in pointerObservers.values {
            observer(current)
        }
    }

    // MARK: - Actions - Drawing the rows

    func hidesSource(_ item: BrowserSidebarReorderItem) -> Bool {
        hidesRow(item.id, in: item.spaceAssignment)
    }

    /// Whether the row `id` of `space` is out of sight: carried, or waiting
    /// for the lift landing on it.
    func hidesRow(_ id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> Bool {
        isLifted(id) || landing.hides(id, in: space)
    }

    func isLifted(_ id: BrowserSidebarReorderItemID) -> Bool {
        lift?.rowIDs.contains(id) == true
    }

    /// The insertion line beside the row `id`, unless it is the one lifted.
    func indicator(
        for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSidebarReorderIndicator? {
        lift?.item.id == id ? nil : picture.indicator(for: id, in: space)
    }

    /// How `space`'s pinned grid lays out the tiles `ids` while a lift is in
    /// flight: without the lifted tiles in the Space they leave, and with a
    /// slot open where a tile is aimed into it, as the core lays them out.
    func pinnedLayout(ids: [BrowserSidebarReorderItemID], in space: BrowserSpaceRuntimeAssignment)
        -> BrowserPinnedTabReorderLayout
    {
        var result = BrowserPinnedTabReorderLayout(ids: ids)
        guard let slots = picture.pinSlots[space.spaceID] else { return result }
        result.liftedIDs = Set(slots.liftedIDs.map(BrowserSidebarReorderItemID.init))
        if let id = lift?.item.id, result.liftedIDs.contains(id) { result.liftedID = id }
        result.insertionIndex = slots.insertionIndex
        return result
    }

    /// `space`'s pinned grid as the lift lays it out, and where it stands,
    /// which the floating lift takes its tile's size and its bounds from.
    private func pinnedGeometry(in space: BrowserSpaceRuntimeAssignment)
        -> (layout: BrowserPinnedTabReorderLayout, frame: CGRect)?
    {
        guard let lift else { return nil }
        let source = picture.layout?.sourceFrame.rect ?? .zero
        // The dragged row can leave its list's run of rows before the grid
        // takes it.
        let column =
            space == lift.item.spaceAssignment
            ? geometry.frame(ofRow: lift.item.id, in: space) ?? source : geometry.column(of: space) ?? source
        guard !column.isEmpty else { return nil }
        let section = BrowserSidebarReorderSection.tabs(placement: .pinned, folderID: nil)
        guard let zone = geometry.restingZone(for: section, in: space, inColumn: column) else { return nil }
        // The tiles in reading order: along each line, then line by line.
        let pinned = geometry.registeredRows(in: space).filter { $0.section == section }
            .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }.map(\.id)
        return (
            zone.pinnedArrangement.arranging(
                pinnedLayout(ids: pinned, in: space).applyingPreferences(
                    width: zone.frame.width, touch: zone.supportsTouch)), zone.frame
        )
    }

    // MARK: - Actions - Lifting

    func stage(
        item: BrowserSidebarReorderItem,
        section: BrowserSidebarReorderSection,
        plan: BrowserSidebarLiftPlan? = nil
    ) {
        cancel()
        sessionGeneration &+= 1
        stagedLift = StagedLift(item: item, section: section, plan: plan)
        armStagedLiftExpiration()
    }

    private func armStagedLiftExpiration() {
        stagedLiftExpirationTask?.cancel()
        let delay = stagedLiftExpiration
        let clock = clock
        stagedLiftExpirationTask = Task { @MainActor [weak self] in
            try? await clock.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            stagedLiftExpirationTask = nil
            guard lift == nil else { return }
            stagedLift = nil
        }
    }

    private func cancelStagedLiftExpiration() {
        stagedLiftExpirationTask?.cancel()
        stagedLiftExpirationTask = nil
    }

    func begin(
        item: BrowserSidebarReorderItem,
        section: BrowserSidebarReorderSection,
        at pointer: CGPoint,
        plan: BrowserSidebarLiftPlan? = nil
    ) {
        pointerContinuation = nil
        lastPointerEvent = nil
        if stagedLift?.item.id != item.id || stagedLift?.section != section {
            sessionGeneration &+= 1
        }
        landing.finish()
        geometry.hold()
        let registered = geometry.row(item.id, in: item.spaceAssignment)?.row
        let frame = registered?.frame
        let rowIDs = item.selectionRowIDs
        lift = Lift(
            item: item,
            section: section,
            rowSize: frame?.size ?? .zero,
            grabOffset: CGSize(
                width: pointer.x - (frame?.minX ?? pointer.x),
                height: pointer.y - (frame?.minY ?? pointer.y)
            ),
            previewRows: item.selection == nil
                ? geometry.folderPreviewRows(for: item)
                : geometry.selectionRows(in: item.spaceAssignment).filter { rowIDs.contains($0.id) },
            plan: plan,
            rowIDs: rowIDs,
            carried: plan?.lift(
                of: item, from: section, holder: registered?.holder, arrangement: registered?.arrangement)
        )
        stagedLift = nil
        cancelStagedLiftExpiration()
        picture.show(nil)
        self.pointer = pointer
        aim()
        notifyPointerObservers()
    }

    func update(pointer: CGPoint) {
        if lift == nil, let staged = stagedLift {
            begin(item: staged.item, section: staged.section, at: pointer, plan: staged.plan)
        }
        guard lift != nil else { return }
        self.pointer = pointer
        awaitRest()
        aim()
        notifyPointerObservers()
    }

    /// Starts waiting for the pointer to rest wherever it moved past the
    /// stillness it is allowed, and aims again once it has.
    private func awaitRest() {
        let stillness = isOverCards ? Self.cardRestStillness : Self.restStillness
        if let restAnchor, hypot(pointer.x - restAnchor.x, pointer.y - restAnchor.y) <= stillness { return }
        restAnchor = pointer
        rests = false
        restTask?.cancel()
        let clock = clock
        restTask = Task { @MainActor [weak self] in
            // A card opens after a shorter pause than anything else waits for.
            try? await clock.sleep(for: Self.cardRestDelay)
            guard !Task.isCancelled, let self, lift != nil else { return }
            if isOverCards {
                rests = true
                aim()
            }
            try? await clock.sleep(for: Self.restDelay - Self.cardRestDelay)
            guard !Task.isCancelled, lift != nil else { return }
            rests = true
            aim()
            for observer in restObservers.values { observer(pointer) }
        }
    }

    /// Whether the lift aims into a list of cards, or at one of them.
    private var isOverCards: Bool {
        guard let target = picture.resolvedTarget else { return false }
        return target.insertion?.arrangement.holdsCards == true || picture.carry?.tabDrop?.onCard != nil
    }

    /// Aims again as what the lift is over moves, with its content when
    /// `contentMoved`. A pause over cards starts anew for what their content
    /// brings under it, so none opens while they scroll.
    private func didMoveUnderLift(contentMoved: Bool) {
        if contentMoved, lift != nil, geometry.holdsCards {
            restAnchor = nil
            awaitRest()
        }
        aim(contentMoved: contentMoved)
    }

    /// Stops waiting for the pointer to rest.
    private func stopAwaitingRest() {
        restTask?.cancel()
        restTask = nil
        restAnchor = nil
        rests = false
    }

    /// Asks the core where the lift aims with the pointer where it is, after
    /// the content under it scrolled when `contentMoved`, over what the
    /// sidebar measured, and shows its answer. A lift with no plan aims
    /// nowhere.
    private func aim(contentMoved: Bool = false) {
        guard let lift, let plan = lift.plan, let carried = lift.carried,
            let next = plan.aim(
                carried, over: geometry.scene(), at: pointer, contentMoved: contentMoved,
                rests: rests, from: picture.carry)
        else { return }
        picture.show(next)
    }

    func end(suppressReleaseActivation: Bool = true) -> BrowserSidebarReorderDrop? {
        defer { reset(suppressesActivation: suppressReleaseActivation) }
        guard picture.constraintMessage == nil, let lift, let plan = lift.plan, let place = picture.carry?.place
        else { return nil }
        return BrowserSidebarReorderDrop(item: lift.item, place: place, plan: plan)
    }

    func cancel(session: BrowserDragSessionToken) {
        guard sessionToken == session else { return }
        cancel()
    }

    func cancel() {
        landing.finish()
        reset(suppressesActivation: true)
    }

    /// Clears everything one lift held, staged or moving, and keeps its row
    /// from taking the release as a press when `suppressesActivation`.
    private func reset(suppressesActivation: Bool) {
        pointerContinuation = nil
        lastPointerEvent = nil
        if lift != nil, suppressesActivation { suppressActivation() }
        lift = nil
        geometry.letGo()
        stagedLift = nil
        cancelStagedLiftExpiration()
        stopAwaitingRest()
        picture.show(nil)
    }

    func yieldToCompetingInteraction() {
        cancel()
    }

    func suppressActivation() {
        isSuppressingActivation = true
        activationSuppressionTask?.cancel()
        activationSuppressionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(
                for: Self.activationSuppression
            )
            guard !Task.isCancelled else { return }
            self?.isSuppressingActivation = false
        }
    }

    // MARK: - Actions - Landing

    /// Captures the projected slot and keeps the art while the core places the lift.
    func prepareLanding() -> BrowserSidebarFloatingLift? {
        guard picture.constraintMessage == nil, var preview = liftPreview, let frame = landingFrame, !frame.isEmpty
        else { return nil }
        let slot = BrowserSidebarReorderLanding(
            frame: frame, joinsSurface: picture.resolvedTarget?.landsOnSurface == true)
        // Floated parts go back into their row as the lift lands.
        preview.floatingParts = nil
        guard landing.presenter?.retainPreview(for: slot, of: preview.item, from: self) == true else { return nil }
        preview.landing = slot
        return preview
    }
}

extension BrowserSidebarReorderState: BrowserStoreFirstObservable {}

/// A lift released where the core may take it: what was lifted, where the
/// core lands it, and the plan it carried.
struct BrowserSidebarReorderDrop: Equatable, Sendable {
    let item: BrowserSidebarReorderItem
    let place: SidebarLandingPlace
    let plan: BrowserSidebarLiftPlan
}
