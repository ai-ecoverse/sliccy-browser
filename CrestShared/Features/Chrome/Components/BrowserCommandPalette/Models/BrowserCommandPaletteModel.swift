import Foundation
import Observation
import SwiftUI

// MARK: - Types

/// A question the palette asks the core off the main thread, the edit it
/// answers, and whether its answer keeps the selected row selected.
private struct PaletteRank {
    let question: PaletteMatches
    let revision: Int
    let keepsSelection: Bool
}

/// The shared palette's rows, keyboard selection and the search provider or
/// scope a person narrowed it to. The core ranks what the palette offers for each
/// query, off the main thread and one query at a time; an answer that arrives
/// after a newer keystroke is dropped, so the latest query always wins, and a
/// key pressed before the first answer for its text waits for it. The query
/// text, the selection, the completion editing and the modifier keys held stay
/// here.
@MainActor
@Observable
final class BrowserCommandPaletteModel {
    // MARK: - Types

    /// Keep the outgoing rows stable while the field restores its original text.
    private enum ResultsRequest: Equatable {
        case hidden
        case requested
        case deferred(UUID)
    }

    // MARK: - Static Variables

    /// How long Return, Tab or Down wait for the off-main answer to what was
    /// typed before the palette asks for it on the main thread.
    private static let keyWait: Duration = .milliseconds(300)
    /// How far apart, in points, the palette and a row may place one pointer
    /// position, as each converts it into window coordinates.
    private static let samePointerTolerance: CGFloat = 0.5
    /// Matches the core's Paste and Go address limit, measured before encoding the query.
    private static let maximumPasteboardAddressLength = 2_048

    // MARK: - Variables

    /// The window the palette speaks for, whose core answers it.
    let browser: BrowserStore
    /// The Space the palette speaks for, or nil when the window shows none.
    let space: SpaceModel?
    /// The color the selected row is tinted in: the Space's accent where
    /// the person chose it in Appearance, else none, and the row is a sheet
    /// of paper as the sidebar's selected tab is.
    var selectionAccent: Color? {
        guard BrowserDeviceAppearanceStore.shared.address.tintsPaletteWithSpaceAccent else { return nil }
        return space?.settings.paint.primary.color
    }
    let selectedTabID: UUID?
    let commands: BrowserCommandPaletteCommandRegistry?
    private let origin: PaletteOrigin?

    /// Seeded text alone does not open the suggestions beneath a top field.
    private var resultsRequest = ResultsRequest.hidden
    var requestedResults: Bool { resultsRequest == .requested }
    var defersResults: Bool {
        if case .deferred = resultsRequest { return true }
        return false
    }
    private(set) var query: String

    private(set) var groups: [BrowserCommandPaletteGroup] = []
    /// Every row, in the order the keyboard steps through them.
    private(set) var items: [BrowserCommandPaletteItem] = []
    private(set) var selectedResultIndex = 0
    private(set) var keyboardSelectionRevision = 0
    private(set) var completionEditing = BrowserURLCompletionEditingState()
    /// The search provider the person narrowed the palette to, or nil.
    private(set) var activeProvider: SearchProvider?
    /// The kind of result the person narrowed the palette to, or nil.
    private(set) var activeScope: PaletteScope?
    /// The modifier keys the person holds, which choose where a row opens.
    private(set) var heldModifiers: ShortcutModifiers = []
    private var frame: PaletteFrame?
    private var completionProposal: AddressContinuation?
    private var field = PaletteFieldText(
        placeholder: "", leaveSearchTitle: nil, leaveSearchLabel: nil)
    private var sequence = 0
    private var shownSequence = 0
    private var isClosed = false
    /// Whether the palette closed because its window stopped showing what it
    /// speaks for, rather than being dismissed. A palette left in place, as a
    /// Start Page's field is, opens again once its window shows that again.
    @ObservationIgnored private var isClosedForSource = false
    private var installsRankedEntry = false
    @ObservationIgnored var applyCompletion: ((String, NSRange) -> Void)?
    /// Replaces the field's text, as entering or leaving a scope does.
    @ObservationIgnored var replaceText: ((String) -> Void)?
    /// Selects the whole address, from its start.
    @ObservationIgnored var selectAddress: (() -> Void)?
    /// Gives the field the keyboard with everything in it selected, a draft
    /// too, as opening its address again does.
    @ObservationIgnored var selectForEditing: (() -> Void)?
    /// Whether the field still selects the whole address, as it does until a
    /// person clicks or types in it.
    @ObservationIgnored var selectsAddress: (() -> Bool)?

    /// The question the core is ranking off the main thread. Canceling it drops
    /// its answer, but the core still finishes it, so it stays here until then
    /// and the next question waits.
    @ObservationIgnored private var rankTask: Task<Void, Never>?
    /// The latest question asked while the core ranks another. A newer one
    /// replaces it, so the ones between are never ranked.
    @ObservationIgnored private var pendingRank: PaletteRank?
    /// The fetch of the search provider's suggestions for the rows shown, which
    /// never holds up a ranking.
    @ObservationIgnored private var suggestionTask: Task<Void, Never>?
    /// A key pressed before the answer to what was typed arrived, and the
    /// wait after which the palette asks for that answer on the main thread.
    @ObservationIgnored private var waitingKey: (() -> Void)?
    /// Whether the waiting key picks a row, as Return and a click do, so a
    /// palette that cannot answer what was typed says so instead.
    @ObservationIgnored private var waitingKeyPicks = false
    @ObservationIgnored private var keyWaitTask: Task<Void, Never>?
    /// Where the pointer last stood over the palette, in window coordinates,
    /// on a row or off them, or nil until the palette hears of it.
    @ObservationIgnored private var lastPointer: CGPoint?
    /// Where the pointer last moved to over the palette, until the row there
    /// takes the selection, or nil since the rows or the keyboard's row last
    /// changed.
    @ObservationIgnored private var movedPointer: CGPoint?
    /// The row the pointer last stood over, as that row reports it, and where.
    @ObservationIgnored private var pointerRow: (index: Int, point: CGPoint)?
    /// The text on the pasteboard when the palette opened, offered with
    /// Paste and Go while the text is still what the palette opened with, or
    /// nil.
    @ObservationIgnored private let pasteboard: String?
    /// What the field held when the palette opened: nothing for a new tab, or
    /// the address of the page the window shows, which a field editing it in
    /// place keeps up with.
    @ObservationIgnored private(set) var openedWith: String

    private let suggestionDebounce: Duration
    private let fetchSuggestions: @Sendable (URL) async throws -> Data
    private let isSourceAvailableAction: (BrowserTabRuntimeAssignment) -> Bool
    private let openQuickWindow: (BrowserTabRuntimeAssignment, URL, String?) -> Bool
    private let didCommit: () -> Void
    private let animateNavigation: (() -> Bool) -> Bool
    private let dismissAction: () -> Void
    /// Where the palette opens a pick when it has no tab of its own.
    private let destination: (any BrowserPaletteDestination)?
    /// Where this platform can open a row, which the modifier keys choose among.
    var openingModifiers: [ShortcutModifiers] {
        guard items.indices.contains(selectedResultIndex) else { return [] }
        return items[selectedResultIndex].ranked.alternates.map(\.modifiers)
    }

    /// How the person set the palette to rank and arrange its rows.
    var preferences: PalettePreferences { BrowserAppPreferenceStore.shared.preferences.palette }

    var providerOffer: PaletteProviderMove? {
        guard case .paletteProviderMove(let offer) = tabMove else { return nil }
        return offer
    }

    var providerChips: [PaletteProviderChip] {
        guard isCurrent else { return [] }
        return frame?.providerChips ?? []
    }

    var scopeOffer: PaletteScopeMove? {
        guard case .paletteScopeMove(let offer) = tabMove else { return nil }
        return offer
    }

    private var tabMove: PaletteMove? {
        guard isCurrent, let tab = frame?.tab else { return nil }
        guard completionEditing.isAtEnd else { return tab.awayFromEnd }
        return urlCompletion == nil ? tab.withoutCompletion : tab.withCompletion
    }

    /// A held proposal can continue into a newer edit while its rows are pending.
    var urlCompletion: AddressCompletion? {
        guard !isClosed, isUnscoped, isCompletionSourceAvailable, completionEditing.canPropose(for: query)
        else { return nil }
        return completionProposal?.continued(to: query)
    }

    /// The selected row's full address when Right Arrow at the end of the field
    /// can fill it for editing, or nil when it cannot.
    var selectedEditableAddress: String? {
        guard isCurrent, completionEditing.isAtEnd, items.indices.contains(selectedResultIndex),
            let address = items[selectedResultIndex].ranked.editableAddress,
            !address.isEmpty,
            !address.utf16.elementsEqual(query.utf16)
        else { return nil }
        return address
    }

    var fieldPlaceholder: String {
        if let provider = activeProvider, field.leaveSearchLabel != nil { return "\(provider.actionTitle)…" }
        if let scope = activeScope, field.leaveSearchLabel != nil {
            return String(localized: "Search \(String(localized: scope.title))…")
        }
        return String(localized: PaletteLabel.placeholder.text)
    }

    var leaveSearchTitle: String? {
        activeProvider.map { String(localized: "Stop searching \($0.title)") }
            ?? (activeScope == nil
                ? nil : field.leaveSearchTitle.map { _ in String(localized: PaletteLabel.showAllResults.text) })
    }

    var leaveSearchLabel: String? {
        activeProvider.map { String(localized: "Stop searching \($0.title)") }
            ?? activeScope.map { String(localized: "Stop searching \(String(localized: $0.title))") }
    }

    /// What assistive technology hears about the completion or provider offer
    /// the field shows, or nil when it shows neither.
    var completionHelp: String? {
        if urlCompletion == nil, let provider = providerOffer {
            return String(localized: "\(provider.provider.actionTitle). Press Tab to enter a query.")
        }
        return urlCompletion.map {
            String(localized: "URL completion: \($0.accepted). Press Tab or Right Arrow to accept.")
        }
    }

    var isCompletionSourceAvailable: Bool {
        if let pageID = origin?.pageID, browser.core.state.pages[pageID] == nil { return false }
        if selectedTabID != nil { return availableSourceAssignment != nil }
        return availableDestination != nil
    }

    /// Where Return opens the selected row while the person holds the keys
    /// they hold: `here` for a row that opens nothing, or keys that choose
    /// nothing.
    var selectedOpening: PaletteOpening {
        guard items.indices.contains(selectedResultIndex) else { return .here }
        return choice(for: items[selectedResultIndex], modifiers: heldModifiers).opening
    }

    private var isCurrent: Bool {
        !isClosed && shownSequence == sequence && !completionEditing.isComposing && isCompletionSourceAvailable
    }

    private var isUnscoped: Bool { activeProvider == nil && activeScope == nil }

    /// The selected row's identity, which a fresh answer to the same text
    /// keeps selected, or moves to the row nearest its place when it is gone.
    private var selectedItemID: String? {
        items.indices.contains(selectedResultIndex) ? items[selectedResultIndex].id : nil
    }

    private var availableSourceAssignment: BrowserTabRuntimeAssignment? {
        guard let sourceAssignment, isSourceAvailableAction(sourceAssignment) else { return nil }
        return sourceAssignment
    }

    private var sourceAssignment: BrowserTabRuntimeAssignment? {
        guard let space, let selectedTabID else { return nil }
        return BrowserTabRuntimeAssignment(tabID: selectedTabID, spaceID: space.id, profileID: space.profileID)
    }

    // MARK: - Initializers

    init(
        browser: BrowserStore,
        space: SpaceModel?,
        selectedTabID: UUID?,
        initialQuery: String,
        commands: BrowserCommandPaletteCommandRegistry?,
        surface: PaletteSurface = .location,
        pageID: UUID? = nil,
        didCommit: @escaping () -> Void = {},
        animateNavigation: @escaping (() -> Bool) -> Bool = { $0() },
        suggestionDebounce: Duration = .milliseconds(250),
        fetchSuggestions: @escaping @Sendable (URL) async throws -> Data = { address in
            try await BrowserSearchSuggestionClient.shared.response(from: address)
        },
        isSourceAvailable: @escaping (BrowserTabRuntimeAssignment) -> Bool,
        openQuickWindow: @escaping (BrowserTabRuntimeAssignment, URL, String?) -> Bool = { _, _, _ in false },
        dismiss: @escaping () -> Void,
        destination: (any BrowserPaletteDestination)? = nil,
        readPasteboard: () -> String? = { nil }
    ) {
        self.browser = browser
        self.space = space
        self.selectedTabID = selectedTabID
        self.commands = commands
        origin = space.map {
            PaletteOrigin(
                windowID: browser.windowID, spaceID: $0.id, tabID: selectedTabID, pageID: pageID, surface: surface)
        }
        query = initialQuery
        self.suggestionDebounce = suggestionDebounce
        self.fetchSuggestions = fetchSuggestions
        isSourceAvailableAction = isSourceAvailable
        self.openQuickWindow = openQuickWindow
        self.didCommit = didCommit
        self.animateNavigation = animateNavigation
        dismissAction = dismiss
        self.destination = destination
        openedWith = initialQuery
        if BrowserAppPreferenceStore.shared.preferences.palette.offers(.pasteAndGo),
            let text = readPasteboard(),
            text.utf16.prefix(Self.maximumPasteboardAddressLength + 1).count <= Self.maximumPasteboardAddressLength
        {
            pasteboard = text
        } else {
            pasteboard = nil
        }
        prepareInitialAnswer()
    }

    // MARK: - Actions - Completion

    func updateCompletionEditing(
        text: String, selection: NSRange, isComposing: Bool, suppressesCompletion: Bool = false
    ) {
        let couldPropose = completionEditing.canPropose(for: query)
        completionEditing.update(text: text, selection: selection, isComposing: isComposing)
        if suppressesCompletion { completionEditing.reject() }
        guard !isComposing else { return }
        if !text.utf16.elementsEqual(query.utf16) {
            dropWaitingKey()
            resultsRequest = .requested
            query = text
            selectedResultIndex = 0
            requestAnswer()
        } else if !installsRankedEntry, couldPropose != completionEditing.canPropose(for: query) {
            // The text is the same, so a key waiting for its answer, such as
            // Return, waits for this one instead.
            requestAnswer()
        }
    }

    func rejectURLCompletion() { completionEditing.reject() }

    func invalidateURLCompletion() {
        completionProposal = nil
        completionEditing.reject()
    }

    @discardableResult
    func acceptURLCompletion() -> Bool {
        guard let proposal = urlCompletion, let applyCompletion else { return false }
        completionEditing.reject()
        applyCompletion(proposal.insertionText, proposal.insertionRange)
        // Return right after Tab must find the accepted address as the primary
        // action even before the off-main answer arrives.
        completionEditing.reject()
        if query.utf16.elementsEqual(proposal.accepted.utf16) {
            selectedResultIndex = 0
            answerSynchronously()
        }
        return true
    }

    /// Fills the selected row's full URL into the field for editing, leaving
    /// any active search provider or scope so Return opens the edited address.
    @discardableResult
    func fillSelectedRowAddress() -> Bool {
        guard let address = selectedEditableAddress, let replaceText else { return false }
        activeProvider = nil
        activeScope = nil
        dropWaitingKey()
        invalidateURLCompletion()
        query = address
        selectedResultIndex = 0
        let wasInstalling = installsRankedEntry
        installsRankedEntry = true
        replaceText(address)
        installsRankedEntry = wasInstalling
        completionEditing.reject()
        requestAnswer()
        return true
    }

    // MARK: - Actions - Keys

    /// Tab: enters the search provider whose shortcut the text is, else
    /// accepts the completion the field shows, else enters the provider or
    /// scope the text names, else moves to the next row. It never moves focus
    /// out of the field.
    func pressTab() {
        waitForAnswer { [weak self] in
            guard let self, let tabMove else { return }
            tabMove.perform(on: self)
        }
    }

    /// Shift-Tab moves to the row before.
    func pressBacktab() { moveSelection(by: -1) }

    /// Return runs the selected row, once the answer to what was typed
    /// arrived. While the palette can no longer act for its window, Return
    /// says so instead.
    func pressReturn(modifiers: EventModifiers = [], locationOnly: Bool = false) {
        guard canAct else { return refuseUnavailable() }
        let mask = ShortcutModifiers(paletteModifiers: modifiers)
        waitForAnswer(picks: true) { [weak self] in
            guard let self else { return }
            if locationOnly {
                // No suggestion is visible. Never run a hidden clipboard offer.
                if let address = items.first(where: { $0.row.kind == .openAddress }) {
                    activate(address, modifiers: mask)
                }
            } else {
                activateSelectedResult(modifiers: mask)
            }
        }
    }

    func hideResults(until token: UUID? = nil) {
        resultsRequest = token.map(ResultsRequest.deferred) ?? .hidden
    }

    func resumeResults(_ token: UUID) {
        guard resultsRequest == .deferred(token) else { return }
        resultsRequest = .hidden
        refreshRankedResults()
    }

    func revealResults() {
        let needsRefresh = defersResults
        resultsRequest = .requested
        if needsRefresh { refreshRankedResults() }
    }

    /// Down moves to the next row, once the answer to what was typed arrived.
    func pressDown() {
        waitForAnswer { [weak self] in self?.moveSelection(by: 1) }
    }

    /// Notes the modifier keys the person holds.
    func updateHeldModifiers(_ modifiers: EventModifiers) {
        let held = ShortcutModifiers(paletteModifiers: modifiers)
        if held != heldModifiers { heldModifiers = held }
    }

    /// Runs `key` now when the rows answer what was typed, or once they do.
    /// The answer comes off the main thread; after a short wait the palette
    /// asks for it on the main thread instead, so a key never acts on rows
    /// that answer an earlier keystroke, such as the search for half a typed
    /// address. A key the person typed past does nothing; a pick whose text
    /// has no answer says so.
    private func waitForAnswer(picks: Bool = false, _ key: @escaping () -> Void) {
        guard !isClosed, isCompletionSourceAvailable else { return }
        guard shownSequence != sequence else {
            key()
            return
        }
        waitingKey = key
        waitingKeyPicks = picks
        keyWaitTask?.cancel()
        keyWaitTask = Task { [weak self] in
            try? await Task.sleep(for: Self.keyWait)
            guard !Task.isCancelled, let self, waitingKey != nil else { return }
            answerSynchronously()
        }
    }

    private func dropWaitingKey() {
        keyWaitTask?.cancel()
        waitingKey = nil
    }

    /// Drops the waiting key because what was typed has no answer: a waiting
    /// pick tells the person it did not open, for `reason`.
    private func failWaitingKey(_ reason: String) {
        let picks = waitingKey != nil && waitingKeyPicks
        dropWaitingKey()
        if picks { refuse(reason) }
    }

    private func runWaitingKey() {
        keyWaitTask?.cancel()
        guard let key = waitingKey else { return }
        waitingKey = nil
        key()
    }

    // MARK: - Actions - Scopes

    func takeOffer(_ offer: PaletteMove) {
        guard isCurrent, !completionEditing.isComposing else { return }
        offer.perform(on: self)
    }

    @discardableResult
    func restoreOpeningAddress() -> Bool {
        guard !query.utf16.elementsEqual(openedWith.utf16) || !isUnscoped else { return false }
        activeProvider = nil
        activeScope = nil
        narrowed(keeping: openedWith)
        return true
    }

    /// Takes the page's new address as the one to go back to, and shows it
    /// where the field still holds the old one, all of it selected, and lists
    /// nothing. A draft, a placed caret or an open list stays as it is.
    func followAddress(_ address: String) {
        guard !isClosed, isCompletionSourceAvailable, !address.isEmpty,
            !address.utf16.elementsEqual(openedWith.utf16)
        else { return }
        let isUntouched =
            query.utf16.elementsEqual(openedWith.utf16) && isUnscoped && selectsAddress?() == true
        openedWith = address
        guard isUntouched, !requestedResults else { return }
        narrowed(keeping: address)
        selectAddress?()
        // The editor reports the replacement as it does a person's edit.
        hideResults()
    }

    @discardableResult
    func leaveScope() -> Bool {
        guard !isUnscoped else { return false }
        activeProvider = nil
        activeScope = nil
        narrowed(keeping: query)
        return true
    }

    private func narrowed(keeping text: String) {
        if !installsRankedEntry { dropWaitingKey() }
        invalidateURLCompletion()
        query = text
        selectedResultIndex = 0
        replaceText?(text)
        if !installsRankedEntry { requestAnswer() }
    }

    // MARK: - Actions - Selection

    func moveSelection(by offset: Int) {
        guard isCurrent, !items.isEmpty else { return }
        rejectURLCompletion()
        selectedResultIndex = (selectedResultIndex + offset + items.count) % items.count
        keyboardSelectionRevision &+= 1
        forgetPointerMovement()
    }

    /// Moves to the first row of the next or previous section.
    func moveSection(by offset: Int) {
        guard isCurrent, !groups.isEmpty,
            let current = groups.firstIndex(where: { $0.items.contains { $0.index == selectedResultIndex } }),
            let first = groups[(current + offset + groups.count) % groups.count].items.first
        else { return }
        rejectURLCompletion()
        selectedResultIndex = first.index
        keyboardSelectionRevision &+= 1
        forgetPointerMovement()
    }

    func selectResult(at index: Int) {
        guard isCurrent, items.indices.contains(index) else { return }
        rejectURLCompletion()
        selectedResultIndex = index
    }

    /// Notes the pointer at `point` over the palette, in window coordinates.
    /// Somewhere other than where it last stood, the pointer moved there, and
    /// the row there takes the selection.
    func pointerMoved(to point: CGPoint) {
        defer { lastPointer = point }
        guard let lastPointer, point != lastPointer else { return }
        movedPointer = point
        selectRowUnderMovedPointer()
    }

    /// Notes that the pointer at `point`, in window coordinates, stands over
    /// the row at `index`, which takes the selection when the pointer moved
    /// there: within the row, or onto it from elsewhere on the palette. A row
    /// that appears or scrolls under a resting pointer, as when the palette
    /// opens, its rows change or the keyboard moves through them, leaves the
    /// selection to the keyboard.
    func pointerMoved(to point: CGPoint, over index: Int) {
        pointerRow = (index, point)
        selectRowUnderMovedPointer()
    }

    /// Selects the row under the pointer once the palette heard the pointer
    /// move to where that row reports it, whichever of the two hears it first.
    /// A move selects once, so a row that later scrolls under the resting
    /// pointer leaves the selection where it is.
    private func selectRowUnderMovedPointer() {
        guard let pointerRow, let movedPointer,
            abs(pointerRow.point.x - movedPointer.x) < Self.samePointerTolerance,
            abs(pointerRow.point.y - movedPointer.y) < Self.samePointerTolerance
        else { return }
        self.movedPointer = nil
        selectResult(at: pointerRow.index)
    }

    /// Forgets the pointer's last move when the results scroll, which can
    /// bring a row under the resting pointer: only the pointer's next move
    /// selects.
    func resultsScrolled() {
        movedPointer = nil
    }

    /// Forgets the pointer's last move and the row it stood over, so only its
    /// next move selects.
    private func forgetPointerMovement() {
        movedPointer = nil
        pointerRow = nil
    }

    /// Forgets the row the person moved to: a row whose kind forgets from
    /// history takes its page out of the Space's history, and what the palette
    /// learned about the row goes. The row the palette leads with is never
    /// forgotten this way.
    @discardableResult
    func forgetSelectedRow() -> Bool {
        guard isCurrent, items.indices.contains(selectedResultIndex),
            let forget = items[selectedResultIndex].ranked.forget
        else { return false }
        guard (try? browser.core.send(forget)) != nil else { return false }
        requestAnswer()
        return true
    }

    private func activateSelectedResult(modifiers: ShortcutModifiers) {
        guard items.indices.contains(selectedResultIndex) else {
            // Return on typed text with no row to run says so.
            if !query.isEmpty { refuse("noRows") }
            return
        }
        activate(items[selectedResultIndex], modifiers: modifiers)
    }

    func activate(_ item: BrowserCommandPaletteItem) {
        activate(item, modifiers: heldModifiers)
    }

    /// Runs `item` once the rows answer what was typed: a row picked while
    /// the answer to a newer keystroke is on its way runs as that answer has
    /// it, and one that answer no longer has says so. A row picked
    /// mid-composition does nothing, since the rows catch up once the text is
    /// committed. A row the palette can no longer act on says so.
    private func activate(_ item: BrowserCommandPaletteItem, modifiers: ShortcutModifiers) {
        guard canAct else { return refuseUnavailable() }
        guard !completionEditing.isComposing else { return }
        waitForAnswer(picks: true) { [weak self] in
            guard let self else { return }
            guard let current = items.first(where: { $0.id == item.id }) else { return refuse("rowGone") }
            choice(for: current, modifiers: modifiers).move.perform(on: self)
        }
    }

    private func choice(for item: BrowserCommandPaletteItem, modifiers: ShortcutModifiers) -> PaletteKeyChoice {
        item.ranked.alternates.first { $0.modifiers == modifiers } ?? item.ranked.primary
    }

    func appear() {
        if isClosed {
            isClosed = false
            isClosedForSource = false
            requestAnswer()
        } else if let frame {
            scheduleSuggestions(for: frame, revision: sequence)
        }
    }

    /// Asks again for the rows of what was typed, as the preferences or
    /// catalogs they rank by change. A key waiting for an answer waits for
    /// this one, which answers the same text.
    func refreshRankedResults() {
        guard !isClosed, isCompletionSourceAvailable else { return }
        requestAnswer()
    }

    /// Asks again for the rows shown with nothing typed, as the tabs they
    /// list change. A key waiting for an answer waits for this one, which
    /// answers the same text.
    func refreshRestingRows() {
        guard !isClosed, isCompletionSourceAvailable, query.isEmpty else { return }
        requestAnswer(keepingSelection: true)
    }

    func sourceBecameUnavailable() {
        guard !isClosed else { return }
        close()
        groups = []
        items = []
        if let surface = origin?.surface, surface != .embedded, surface != .preview {
            dismissAction()
        } else {
            isClosedForSource = true
        }
    }

    /// Opens a palette left in place again once its window shows what it
    /// speaks for again, as a Start Page's field kept behind a Space's lock
    /// does once the Space unlocks.
    func sourceBecameAvailable() {
        guard isClosed, isClosedForSource else { return }
        isClosed = false
        isClosedForSource = false
        requestAnswer()
    }

    func close() {
        isClosed = true
        isClosedForSource = false
        dropAnswers()
        dropWaitingKey()
        invalidateURLCompletion()
    }

    func dismiss() {
        if origin?.surface != .embedded { close() }
        dismissAction()
    }

    /// Returns once nothing is being ranked or fetched.
    func waitForPendingResults() async {
        while let task = rankTask ?? suggestionTask { await task.value }
    }

    // MARK: - Actions - Refusals

    /// Whether a pick can run at all: the palette is open and still speaks for
    /// what its window shows.
    private var canAct: Bool {
        !isClosed && isCompletionSourceAvailable
    }

    /// Tells the person, at the top of the window, that what they picked did
    /// not open, or as `notice` says, and notes `reason` in the palette's log.
    private func refuse(_ reason: String, saying notice: BrowserNotice = .pickRefused) {
        logRefusal(reason)
        BrowserNoticeCenter.shared.post(notice, for: browser.windowID)
    }

    /// Refuses a pick the palette cannot act on now because it no longer
    /// speaks for what its window shows. One that arrives after the palette
    /// was dismissed, as a second Return after a pick does, is only logged:
    /// nothing it offered is left to open.
    private func refuseUnavailable() {
        guard !isClosed || isClosedForSource else { return logRefusal("closed") }
        refuse("sourceUnavailable")
    }

    private func logRefusal(_ reason: String) {
        DiagnosticLog.palette.notice("Refused a pick from the \(origin?.surface.name ?? "palette") palette: \(reason)")
    }

    // MARK: - Actions - Activation

    private func selectDetachedTab(_ tabID: UUID) -> Bool {
        guard let destination = availableDestination, let space else { return false }
        return destination.selectTab(
            BrowserTabRuntimeAssignment(tabID: tabID, spaceID: space.id, profileID: space.profileID))
    }

    /// The palette's destination, when it opens into the palette's Space and
    /// can act now.
    private var availableDestination: (any BrowserPaletteDestination)? {
        guard let destination, let space,
            destination.source == BrowserSpaceRuntimeAssignment(spaceID: space.id, profileID: space.profileID),
            destination.isAvailable
        else { return nil }
        return destination
    }

    // MARK: - Actions - Presentation

    /// The keys of the command `row` runs, or nil for a row that runs none or
    /// one without keys.
    func keyCaps(for row: PaletteRow) -> [KeyCap]? {
        guard let caps = row.command.flatMap({ commands?.keyCaps($0) }), !caps.isEmpty else { return nil }
        return caps
    }

    /// The tab a row shows, for its icon.
    func tab(for row: PaletteRow) -> TabStateModel? {
        row.tabID.flatMap { space?.shownTab($0) }
    }

    /// The icon a row wears for its site: that of the first tab the core names
    /// for it that wears one, or nil. The palette never fetches one.
    func siteIcon(for row: PaletteRow) -> FaviconAssets.Image? {
        let favicons = browser.core.state.favicons
        return row.iconTabIDs.lazy.compactMap { favicons.icon(of: $0) }.first
    }

    /// The engine a row's tab runs on, when its icon wears that engine's
    /// badge, for what the row says to VoiceOver.
    func engineBadge(for row: PaletteRow) -> EngineKind? {
        row.tabID.flatMap(browser.core.state.engineBadge(forTab:))
    }

    /// The search provider a row searches with, for its icon.
    func searchProvider(for row: PaletteRow) -> SearchProvider? {
        row.provider
    }

    // MARK: - Actions - Answers

    private func question(remote: PaletteRemoteReply? = nil) -> PaletteMatches? {
        guard let origin else { return nil }
        let narrowing: PaletteNarrowing
        if let activeProvider {
            narrowing = .paletteProviderFilter(PaletteProviderFilter(name: activeProvider.name))
        } else if let activeScope {
            narrowing = .paletteScopeFilter(PaletteScopeFilter(scope: activeScope))
        } else {
            narrowing = .paletteUnfiltered(PaletteUnfiltered())
        }
        return PaletteMatches(
            origin: origin, text: query, narrowing: narrowing,
            allowsCompletion: isUnscoped && completionEditing.canPropose(for: query),
            pasteboard: query.isEmpty || query.utf16.elementsEqual(openedWith.utf16) ? pasteboard : nil,
            remote: remote, pageFacts: nil,
            externalApplicationName: isUnscoped ? commands?.externalApplicationName(query) : nil)
    }

    private func prepareInitialAnswer() {
        guard let question = question() else { return }
        do {
            show(try browser.core.query(question), for: sequence)
        } catch {
            answerRefused(error)
        }
    }

    private func answerSynchronously() {
        guard let question = question(), isCompletionSourceAvailable else {
            failWaitingKey("sourceUnavailable")
            return
        }
        dropAnswers()
        let asked = sequence
        do {
            let answer = try browser.core.query(question)
            show(answer, for: asked)
            scheduleSuggestions(for: answer, revision: asked)
        } catch {
            answerRefused(error)
        }
    }

    /// A newer edit replaces the question and any fetch it had started. A
    /// fresh answer to the same text keeps the selected row selected.
    private func requestAnswer(keepingSelection: Bool = false) {
        sequence &+= 1
        dropAnswers()
        // Keep the outgoing draft rows stable until the restored address's
        // suggestions can replace them out of sight.
        guard !isClosed, !defersResults, let question = question() else { return }
        rank(PaletteRank(question: question, revision: sequence, keepsSelection: keepingSelection))
    }

    /// Drops the answers on their way, and the question waiting its turn.
    private func dropAnswers() {
        pendingRank = nil
        rankTask?.cancel()
        suggestionTask?.cancel()
        suggestionTask = nil
    }

    private func rank(_ rank: PaletteRank) {
        pendingRank = rank
        rankNext()
    }

    /// Ranks the waiting question once the core is done with the one before.
    private func rankNext() {
        guard rankTask == nil, let rank = pendingRank else { return }
        pendingRank = nil
        let core = browser.core
        rankTask = Task { [weak self] in
            var result: Result<PaletteFrame, Rejection>?
            if !Task.isCancelled { result = await Self.answer(rank.question, from: core) }
            guard let self else { return }
            rankTask = nil
            if let result, !Task.isCancelled { install(result, of: rank) }
            rankNext()
        }
    }

    private func install(_ result: Result<PaletteFrame, Rejection>, of rank: PaletteRank) {
        let mergesSuggestions = rank.question.remote != nil
        guard rank.revision == sequence, !mergesSuggestions || isCurrent else { return }
        switch result {
        case .success(let answer):
            show(answer, for: rank.revision, keeping: rank.keepsSelection ? selectedItemID : nil)
            if !mergesSuggestions { scheduleSuggestions(for: answer, revision: rank.revision) }
        case .failure(let rejection):
            answerRefused(rejection)
        }
    }

    private func scheduleSuggestions(for answer: PaletteFrame, revision: Int) {
        guard sequence == revision, answer.suggestionAddress != nil, isCurrent else { return }
        suggestionTask?.cancel()
        suggestionTask = Task { [weak self] in
            await self?.mergeSuggestions(for: answer, revision: revision)
            // A canceled fetch no longer holds the place a newer one may have.
            if !Task.isCancelled { self?.suggestionTask = nil }
        }
    }

    private func mergeSuggestions(for answer: PaletteFrame, revision: Int) async {
        guard revision == sequence, isCurrent,
            let address = answer.suggestionAddress, let url = URL(string: address)
        else { return }
        let data: Data
        do {
            try await Task.sleep(for: suggestionDebounce)
            data = try await fetchSuggestions(url)
        } catch {
            // The local results are already available if transport fails.
            return
        }
        guard !Task.isCancelled, revision == sequence, isCurrent,
            !data.isEmpty, data.count <= BrowserSearchSuggestionClient.maximumResponseByteCount
        else { return }
        let core = browser.core
        let parsed = await Task.detached(priority: .userInitiated) {
            Result { try core.query(ParseOpenSearchSuggestions(body: data)) }
        }.value
        guard !Task.isCancelled, revision == sequence, isCurrent,
            case .success(let reply) = parsed, !reply.suggestions.isEmpty,
            let question = question(remote: PaletteRemoteReply(address: address, suggestions: reply.suggestions))
        else { return }
        rank(PaletteRank(question: question, revision: revision, keepsSelection: true))
    }

    private func show(_ answer: PaletteFrame, for asked: Int, keeping selected: String? = nil) {
        shownSequence = asked
        frame = answer
        field = answer.field
        groups = BrowserCommandPaletteGroup.groups(of: answer)
        items = groups.flatMap(\.items)
        forgetPointerMovement()
        completionProposal = answer.continuation
        if let selected {
            // The highlighted row stays highlighted. When it is gone, the row
            // now nearest its place is, or none when no rows are left.
            selectedResultIndex =
                items.firstIndex { $0.id == selected } ?? min(selectedResultIndex, max(items.count - 1, 0))
        } else if !items.indices.contains(selectedResultIndex) {
            selectedResultIndex = 0
        }

        if isCurrent, isUnscoped, let entry = answer.entry {
            installsRankedEntry = true
            entry.perform(on: self)
            installsRankedEntry = false
        }
        if asked == sequence, isCurrent { runWaitingKey() }
    }

    private func answerRefused(_ rejection: Rejection) {
        failWaitingKey(DiagnosticLog.describe(rejection))
        switch rejection {
        case .paletteProviderUnavailable where activeProvider != nil:
            leaveScope()
        default:
            frame = nil
            groups = []
            items = []
            completionProposal = nil
        }
    }

    private nonisolated static func answer(_ question: PaletteMatches, from core: CrestCore) async -> Result<
        PaletteFrame, Rejection
    > {
        await Task.detached(priority: .userInitiated) {
            Result { () throws(Rejection) in try core.query(question) }
        }.value
    }
}

extension BrowserCommandPaletteModel: PaletteMovePerformer {
    // MARK: - Actions - Moves

    func paletteAcceptMove(_ value: PaletteAcceptMove) {
        acceptURLCompletion()
    }

    func paletteNextMove(_ value: PaletteNextMove) {
        moveSelection(by: 1)
    }

    func paletteProviderMove(_ value: PaletteProviderMove) {
        activeProvider = value.provider
        activeScope = nil
        field = value.field
        narrowed(keeping: value.text)
    }

    func paletteScopeMove(_ value: PaletteScopeMove) {
        activeScope = value.scope
        activeProvider = nil
        field = value.field
        narrowed(keeping: value.text)
    }

    func paletteCommandMove(_ value: PaletteCommandMove) {
        guard commands?.perform(value.command) == true else {
            return refuse("commandUnavailable", saying: .commandRefused(value.command))
        }
        finish(value.remember)
    }

    func paletteSettingsMove(_ value: PaletteSettingsMove) {
        guard let destination = BrowserSettingsDestination.all.first(where: { $0.name == value.destination.name }),
            commands?.openSettings(destination) == true
        else { return refuse("settingsUnavailable") }
        finish(value.remember)
    }

    func paletteCopyMove(_ value: PaletteCopyMove) {
        guard let commands else { return }
        commands.copy(value.text)
        dismiss()
    }

    func paletteNativeOpenMove(_ value: PaletteNativeOpenMove) {
        guard value.origin == origin, isCurrent, let url = URL(address: value.address) else {
            return refuse("stalePick")
        }
        let fallbackInput = value.httpFallback == nil ? nil : query
        let opened: Bool
        if let source = availableSourceAssignment {
            opened = openQuickWindow(source, url, fallbackInput)
        } else {
            opened = availableDestination?.openURL(url, fallbackInput: fallbackInput) == true
        }
        guard opened else { return refuse("quickWindowUnavailable") }
        finish(value.remember)
    }

    func paletteOpenExternalMove(_ value: PaletteOpenExternalMove) {
        guard let commands, value.origin == origin, isCurrent, isUnscoped,
            let url = URL(string: value.address, encodingInvalidCharacters: false)
        else { return refuse("stalePick") }
        let link = browser.core.linkToCopy(url)
        guard link.url == url else { return refuse("externalApplicationUnavailable") }
        let revision = sequence
        Task { [weak self] in
            do {
                let opened = try await commands.openExternalApplication(link) { [weak self] in
                    guard let self else { return false }
                    return isCurrent && sequence == revision && origin == value.origin
                }
                if opened, self?.sequence == revision { self?.dismiss() }
            } catch {
                self?.refuse("externalApplicationUnavailable")
            }
        }
    }

    func paletteSpaceMove(_ value: PaletteSpaceMove) {
        if origin?.surface == .detached {
            guard commands?.switchSpace(value.spaceID) == true else { return refuse("spaceUnavailable") }
            finish(value.commit.remember)
        } else {
            paletteCommitMove(PaletteCommitMove(commit: value.commit))
        }
    }

    func paletteCommitMove(_ value: PaletteCommitMove) {
        let commit = value.commit
        guard canAct else { return refuseUnavailable() }
        guard commit.origin == origin, isCurrent else { return refuse("stalePick") }
        if origin?.surface == .detached {
            guard takeDetachedPick(commit.target) else { return refuse("detachedPickUnavailable") }
            finish(commit.remember)
            return
        }
        if case .paletteAddressTarget = commit.target {
            _ = animateNavigation { sendPick(commit) }
        } else {
            _ = sendPick(commit)
        }
    }

    private func sendPick(_ commit: CommitPalettePick) -> Bool {
        do {
            try browser.core.send(commit)
        } catch {
            refuse(DiagnosticLog.describe(error))
            return false
        }
        didCommit()
        dismiss()
        return true
    }

    private func takeDetachedPick(_ target: PalettePickTarget) -> Bool {
        switch target {
        case .paletteTabTarget(let tab): selectDetachedTab(tab.tabID)
        case .paletteArchiveTarget(let archive): commands?.reopenArchivedTab(archive.tabID) == true
        case .paletteSpaceTarget(let space): commands?.switchSpace(space.spaceID) == true
        case .paletteAddressTarget: false
        }
    }

    private func finish(_ remember: RememberPalettePick?) {
        if let remember { _ = try? browser.core.send(remember) }
        dismiss()
    }
}

extension ShortcutModifiers {
    // MARK: - Initializers

    init(paletteModifiers modifiers: EventModifiers) {
        self = []
        if modifiers.contains(.command) { insert(.command) }
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.option) { insert(.option) }
    }
}

extension EventModifiers {
    // MARK: - Initializers

    init(paletteModifiers modifiers: ShortcutModifiers) {
        self = []
        if modifiers.contains(.command) { insert(.command) }
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.option) { insert(.option) }
    }
}

extension PalettePreferences {
    /// Whether the palette offers results of `source`.
    func offers(_ source: PaletteSource) -> Bool {
        sources.first { $0.source == source }?.isEnabled ?? false
    }
}
