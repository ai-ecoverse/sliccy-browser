import SwiftUI

/// Site Controls for one page while they are open: what they show, read from
/// the core's read model, the command catalog and the page, and where they
/// are, the root or a page opened over it. A platform shows the same model in
/// its own shell, a popover or a sheet; what differs by platform comes from
/// ``SiteControlsPlatform`` as data.
@Observable
@MainActor
final class SiteControlsModel {
    // MARK: - Types

    /// Holds the cached `PageSiteControls` answer and refreshes it only when a
    /// relevant core batch lands, so repeated getters in one render pass reuse
    /// the same FFI result.
    @MainActor
    @Observable
    fileprivate final class PreparedAnswer {
        var content: SiteControlsContent?

        init(_ content: SiteControlsContent?) {
            self.content = content
        }
    }

    /// One action as a tile, a row or the editor shows it now.
    struct ActionItem: Identifiable {
        let action: SiteControlAction
        let state: SiteControlActionState

        var id: String { action.name }
        var isOn: Bool { state.isOn }

        var title: LocalizedStringResource {
            state.title ?? (state.isOn ? action.onTitle : nil) ?? action.title
        }

        var symbol: String { (state.isOn ? action.onSymbol : nil) ?? action.symbol }
    }

    /// An action the person drags within Site Controls, from the row on top
    /// or the editor's list, drawn as its tile under the pointer.
    struct ActionDrag {
        /// Which drag this is, so a gesture that ends late drops only its own.
        let id = UUID()
        let action: SiteControlAction
        /// Whether it was picked up from the row on top, which letting it go
        /// away from the row takes it off.
        let isFromRow: Bool
        /// The tile's size as it follows the pointer.
        let size: CGSize
        /// Where the pointer holds the tile, from the tile's center.
        let grab: CGSize
        /// Where the pointer is, in ``SiteControlsModel/space``.
        var location: CGPoint
        /// Where the core lands the action with the pointer there.
        fileprivate(set) var aim: StripAim?

        /// The tile's center as it follows the pointer.
        var center: CGPoint { CGPoint(x: location.x - grab.width, y: location.y - grab.height) }
    }

    /// The row on top as it is laid out: its frame in
    /// ``SiteControlsModel/space``, the room between two of its tiles, and
    /// which end its first tile stands at.
    struct ActionRow: Equatable {
        var frame = CGRect.zero
        var spacing: CGFloat = 0
        var direction = LayoutDirection.leftToRight

        /// Where its places stand when `count` of them share its width, in
        /// order, counted from the left as the pointer is.
        func places(_ count: Int) -> [CGRect] {
            let pitch = (frame.width + spacing) / CGFloat(count)
            return (0..<count).map {
                CGRect(x: pitch * CGFloat($0), y: frame.minY, width: max(pitch - spacing, 0), height: frame.height)
                    .mirrored(in: frame.width, reading: direction).offsetBy(dx: frame.minX, dy: 0)
            }
        }

        /// The place, of `count`, that a press at `point` takes hold of: the
        /// one it is on, or the one before the gap it is in.
        func place(at point: CGPoint, of count: Int) -> Int? {
            places(count).lastIndex { direction == .rightToLeft ? $0.maxX >= point.x : $0.minX <= point.x }
        }
    }

    // MARK: - Static Variables

    /// The space a drag's pointer and the row on top are measured in: all of
    /// Site Controls.
    static let space = NamedCoordinateSpace.named("crest.site-controls")

    // MARK: - Variables

    let platform: any SiteControlsPlatform

    /// The pages open over the root, the root first left out.
    private(set) var path: [SiteControlsPage] = []
    /// The root's height as last laid out, which every page keeps so a
    /// popover never resizes as the person moves between them.
    var rootHeight: CGFloat?
    /// Whether the actions page edits the row on top rather than running the rest.
    var isEditingActions = false
    /// The slot of the row on top the editor puts the next chosen action in.
    var selectedSlot = 0
    /// Whether a waiting permission request is answered for the page's Space
    /// from now on, rather than this once.
    var remembersPermission = true
    /// The action being dragged, from the row on top or the editor's list.
    private(set) var drag: ActionDrag?
    /// The row on top as it is laid out now, which a drag lands in.
    var actionRow = ActionRow() {
        didSet { carry() }
    }
    @ObservationIgnored private let click = BrowserDragClick()
    @ObservationIgnored private var preparedState: (question: PageSiteControls, answer: PreparedAnswer)?

    var page: BrowserPlatformPage { platform.page }
    var core: CrestCore { platform.core }

    // MARK: - Initializers

    init(platform: any SiteControlsPlatform, page: SiteControlsPage? = nil) {
        self.platform = platform
        if let page { path = [page] }
    }

    // MARK: - Actions - Navigation

    /// The page open on top, or nil while the root shows.
    var shownPage: SiteControlsPage? { path.last }

    /// Opens `page` over what shows.
    func open(_ page: SiteControlsPage) {
        guard path.last != page else { return }
        drag = nil
        path.append(page)
    }

    /// Opens the actions page editing the row on top, with the first slot chosen.
    func editActions(selecting slot: Int = 0) {
        isEditingActions = true
        selectedSlot = slot
        open(.actions)
    }

    /// Goes back to the root from any page, as a request that waits there does.
    func showRoot() {
        drag = nil
        path.removeAll()
        isEditingActions = false
    }

    /// Goes back to what showed before the page on top.
    func back() {
        guard !path.isEmpty else { return }
        drag = nil
        if path.removeLast() == .actions { isEditingActions = false }
    }

    // MARK: - Actions - Identity

    /// The current document and the core's panel for the window that hosts it.
    var prepared: SiteControlsContent? {
        let question = PageSiteControls(pageID: page.corePage.id, hasCertificate: platform.certificateReview != nil)
        if let state = preparedState, state.question == question {
            return state.answer.content
        }
        let answer = PreparedAnswer(try? core.query(question))
        let trigger = SiteControls(
            windowID: UUID(), pageID: question.pageID, hasCertificate: question.hasCertificate, pageFacts: nil)
        core.follow(trigger, owner: answer) { [weak core, weak answer] in
            guard let core, let answer else { return }
            answer.content = try? core.query(question)
        }
        preparedState = (question, answer)
        return answer.content
    }

    /// The page's title, or its host while it has none.
    var title: String {
        if let prepared { return prepared.heading }
        if !page.live.title.isEmpty { return page.live.title }
        return host ?? String(localized: SiteControlLabel.controls.text)
    }

    /// The host of the site the page shows.
    var host: String? {
        prepared?.host ?? page.live.displayURL?.host().flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The displayed origin and the current document's connection reading.
    var origin: SiteOrigin? {
        prepared?.target.origin ?? page.live.displayURL.flatMap(SiteOrigin.init(url:))
    }

    var security: PageSecurity { page.live.security }

    private var connection: SiteConnectionReading? {
        guard platform.offersCertificates || !security.isSecure else { return nil }
        return prepared?.connection
    }

    private var isUnconfirmedSecure: Bool {
        platform.offersCertificates && security.isSecure && page.live.displayURL?.webScheme?.isSecure == true
            && platform.certificateReview == nil
    }

    var connectionTitle: String {
        connection?.title
            ?? String(localized: isUnconfirmedSecure ? SiteControlLabel.connectionUnconfirmed.text : security.title)
    }

    var connectionSymbol: String { connection?.symbol ?? (isUnconfirmedSecure ? "lock" : security.symbol) }

    var connectionTint: Color {
        if let connection { return CrestStatusTone(connection.tone)?.color ?? .secondary }
        if isUnconfirmedSecure { return .secondary }
        if security.isSecure { return CrestColor.success }
        return security.isHazardous ? CrestColor.danger : CrestColor.warning
    }

    // MARK: - Actions - Actions

    /// The actions on top, as they stand for the page now.
    var topActions: [ActionItem] {
        core.state.siteControlTopActions.actions.map(item)
    }

    /// Every action the device offers for the page now, in catalog order.
    var offeredActions: [SiteControlAction] {
        SiteControlAction.all.filter { $0.isOffered(in: core.state) && platform.state(of: $0).isOffered }
    }

    /// The offered actions not on top, which More Actions counts.
    var moreActions: [SiteControlAction] {
        let top = Set(core.state.siteControlTopActions.actions)
        return offeredActions.filter { !top.contains($0) }
    }

    /// `action` as it stands for the page now. One whose state follows the
    /// page's tab, such as Pin Tab, is on while the tab is in that place.
    func item(_ action: SiteControlAction) -> ActionItem {
        var state = platform.state(of: action)
        if let placement = action.onWhileTabIs { state.isOn = platform.tab?.placement == placement }
        return ActionItem(action: action, state: state)
    }

    /// Runs `action`, putting Site Controls away first unless the action
    /// shows its result in them or in a notice.
    func run(_ action: SiteControlAction) {
        guard platform.state(of: action).isAvailable else { return }
        if !action.keepsSiteControlsOpen { platform.dismiss() }
        platform.run(action)
    }

    /// Puts `action` in `slot` of the row on top; one already there trades places.
    func place(_ action: SiteControlAction, in slot: Int) {
        _ = try? core.send(PlaceSiteControlTopAction(action: action, slot: slot))
    }

    /// Puts `action` in the slot the editor chose, and moves the choice on to
    /// the next slot, or back to the first after the last one there can be.
    func placeInSelectedSlot(_ action: SiteControlAction) {
        place(action, in: selectedSlot)
        let next = selectedSlot + 1
        let slots = min(core.state.siteControlTopActions.actions.count + 1, SiteControlTopActions.maximumCount)
        selectedSlot = next < slots ? next : 0
    }

    /// Moves `action` to `index` of the actions on top, or brings it in there.
    func move(_ action: SiteControlAction, to index: Int) {
        _ = try? core.send(MoveSiteControlTopAction(action: action, index: index))
    }

    /// Takes `action` off the top, unless it is the last one there.
    func remove(_ action: SiteControlAction) {
        _ = try? core.send(RemoveSiteControlTopAction(action: action))
        selectedSlot = min(selectedSlot, max(core.state.siteControlTopActions.actions.count - 1, 0))
    }

    func resetActions() {
        _ = try? core.send(ResetSiteControlTopActions())
        selectedSlot = 0
    }

    // MARK: - Actions - Menus

    /// The Space the row `choice` opens the page in, or nil when it opens none.
    func space(of choice: MenuChoice) -> SpaceModel? {
        choice.destinationSpaceID.flatMap(platform.space(_:))
    }

    /// Runs the row `choice` of one of the core's menus. A row that leads to
    /// another Space puts Site Controls away first, and one that edits the row
    /// on top opens the editor at its slot.
    func choose(_ choice: MenuChoice) {
        guard let windowID = prepared?.target.windowID else { return }
        let core = core
        if case .siteControlSpaceChoice = choice {
            platform.dismiss { core.choose(choice, in: windowID) }
            return
        }
        core.choose(choice, in: windowID)
        guard case .siteControlSlotChoice(let edit) = choice else { return }
        selectedSlot = min(selectedSlot, max(core.state.siteControlTopActions.actions.count - 1, 0))
        if edit.edit.opensEditor { editActions(selecting: edit.slot) }
    }

    // MARK: - Actions - Dragging

    /// Picks `drag`'s action up, unless one is already being dragged.
    func pickUp(_ drag: ActionDrag) {
        guard self.drag == nil else { return }
        self.drag = aimed(drag)
    }

    /// Carries the dragged action on to `location`, in ``space``, or holds it
    /// where it is for nil, over the row as it stands now.
    func carry(to location: CGPoint? = nil) {
        guard var drag else { return }
        if let location { drag.location = location }
        self.drag = aimed(drag)
    }

    /// Lets the dragged action go: over the row it lands where the gap is;
    /// away from the row, one picked up from there leaves it unless it is the
    /// last one; anywhere else nothing changes.
    func endDrag() {
        carry()
        guard let drag else { return }
        if let index = dropIndex {
            move(drag.action, to: index)
        } else if dragRemoves {
            remove(drag.action)
        }
        self.drag = nil
        click.ignore()
    }

    /// Drops the dragged action where it came from, as a drag the system
    /// takes away does: the drag `id` names, or whichever is under way.
    func cancelDrag(_ id: UUID? = nil) {
        guard let drag, id == nil || drag.id == id else { return }
        self.drag = nil
        click.ignore()
    }

    /// The pointer that carried an action let go.
    func pointerReleased() {
        click.released()
    }

    /// Whether a click is the one a drag just ended with, which runs nothing.
    var suppressesActivation: Bool { click.isIgnored }

    /// Where in the row on top the dragged action would land, while it is
    /// held over the row; nil elsewhere.
    var dropIndex: Int? { drag?.aim?.index }

    /// Whether letting the dragged action go now takes it off the row: it
    /// came from there, it is held away from the row, and others stay.
    var dragRemoves: Bool { drag?.aim?.takesOut == true }

    /// How many places the row on top shows: every one there can be, the
    /// empty ones too, in the editor, and elsewhere one for each action.
    private var shownPlaces: Int {
        isEditingActions && shownPage != nil
            ? SiteControlTopActions.maximumCount : core.state.siteControlTopActions.actions.count
    }

    /// `drag` with the core's answer to where its action lands now.
    private func aimed(_ drag: ActionDrag) -> ActionDrag {
        let row = StripScene(
            .siteActions, slots: actionRow.places(shownPlaces), bounds: actionRow.frame, reach: CrestSpacing.medium,
            readsRightToLeft: actionRow.direction == .rightToLeft)
        var aimed = drag
        aimed.aim =
            row.aim(
                lifted: core.state.siteControlTopActions.actions.firstIndex(of: drag.action),
                isBroughtIn: !drag.isFromRow, at: drag.location, holding: drag.grab, previous: drag.aim?.index, by: core
            ) ?? drag.aim
        return aimed
    }

    // MARK: - Actions - Waiting

    /// Answers the waiting request: for the page's Space, or this once.
    func answer(_ request: BrowserPagePermissionController.Request, allows: Bool) {
        page.sitePermissionRequests.answer(request, allows: allows, remembers: remembersPermission)
        remembersPermission = true
    }

    // MARK: - Actions - Blocking

    /// What the page's Space offers for blocking on its site, or nil where it
    /// blocks nothing.
    var contentBlocking: SiteContentBlockingSwitch? {
        SiteContentBlockingSwitch(core: core, spaceID: page.spaceID, url: page.live.documentURL)
    }

    /// Whether the page's engine blocks ads and trackers at all.
    var offersContentBlocking: Bool {
        BrowserCommand.toggleContentBlocking.isOffered(in: core.state)
    }

    var blockedElements: BrowserBlockedElements {
        BrowserBlockedElements(core: core, pageURL: page.live.documentURL, engine: page.corePage.state?.engine)
    }

    /// The level every site blocks at, or Custom where the person changed
    /// which lists it turns on.
    var blockingLevelTitle: LocalizedStringResource {
        let lists = core.state.filterLists
        return lists.isCustomized ? "Custom" : lists.level.title
    }

    // MARK: - Actions - Permissions

    /// The capabilities this device's pages can use, each with its decision
    /// for the site in the page's Space.
    var permissions: [(permission: SitePermission, decision: SitePermissionDecision)] {
        guard let origin else { return [] }
        let capabilities =
            prepared?.permissions.map(\.permission)
            ?? SitePermission.all.filter { $0.platforms.contains(.current) }
        return capabilities.filter { $0 != .automaticPictureInPicture }.map {
            ($0, page.permissionCenter.decision(for: $0, origin: origin, in: page.spaceID))
        }
    }

    var blocksAutomaticPictureInPicture: Bool {
        guard let origin else { return false }
        return page.permissionCenter.decision(
            for: .automaticPictureInPicture, origin: origin, in: page.spaceID
        ).verdict == .deny
    }

    /// Whether the site asked for `permission`: a decision for it stands, it
    /// waits on the person now, or the page tried a pop-up it blocked.
    func wasAsked(for permission: SitePermission, decision: SitePermissionDecision) -> Bool {
        decision.verdict != .ask || page.sitePermissionRequests.current?.permission == permission
            || (permission == .popups && page.blockedPopupNotice != nil)
            || appChoices(for: permission, decision: decision) != nil
    }

    /// What the row for the apps a site's links open reads when the Space
    /// lets it open some without asking or blocks some, as the core names
    /// them; nil otherwise.
    func appChoices(for permission: SitePermission, decision: SitePermissionDecision) -> String? {
        guard permission == .externalApplications,
            let selection = prepared?.permissions.first(where: { $0.permission == permission })?.selection,
            selection != String(localized: permission.title(for: decision))
        else { return nil }
        return selection
    }

    /// What the Permissions row says where it has no room for a capability's
    /// name: how many are allowed or blocked, or Ask.
    var compactPermissionSummary: String {
        let decided = permissions.filter { $0.decision.verdict != .ask }
        let allowed = decided.filter { $0.decision.grants }.count
        if allowed > 0 { return String(localized: "\(allowed) allowed") }
        return decided.isEmpty ? String(localized: "Ask") : String(localized: "\(decided.count) blocked")
    }

    /// What the Permissions row says: the one capability allowed or blocked,
    /// how many are, or Ask.
    var permissionSummary: String {
        let decided = permissions.filter { $0.decision.verdict != .ask }
        let allowed = decided.filter { $0.decision.grants }
        if let only = allowed.first, allowed.count == 1 {
            return String(localized: "\(String(localized: only.permission.title)) allowed")
        }
        if allowed.count > 1 { return String(localized: "\(allowed.count) allowed") }
        if let only = decided.first, decided.count == 1 {
            return String(localized: "\(String(localized: only.permission.title)) blocked")
        }
        if decided.count > 1 { return String(localized: "\(decided.count) blocked") }
        return String(localized: "Ask")
    }

    // MARK: - Actions - Downloads

    /// The downloads of the page's Space, newest first.
    var downloads: [DownloadState] {
        core.state.downloads.filter { $0.profileID == page.profileID }
    }

    /// What the Downloads row says: how many are under way, else how many
    /// the person has not seen yet, or nothing.
    var downloadsSummary: String? {
        let live = downloads.filter(\.phase.isTransferring).count
        if live > 0 { return String(localized: "\(live) in progress") }
        let unseen = platform.newDownloadCount
        return unseen > 0 ? String(localized: "\(unseen) new downloads") : nil
    }

    /// Opens the downloads: the device's own list where it has one, after
    /// Site Controls go away, or else the Downloads page.
    func openDownloads() {
        guard let showsDownloads = platform.showsDownloads else {
            open(.downloads)
            return
        }
        platform.dismiss()
        showsDownloads()
    }

    // MARK: - Actions - Zoom

    var zoomLabel: String { page.pageZoom.pageZoomPercentage }

    var canZoom: Bool { platform.canRun(.zoomIn) || platform.canRun(.zoomOut) }
}
