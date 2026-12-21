import Foundation
import Observation

// MARK: - Types

/// A login the person chose on a step that asked only for the username, which
/// the site's password step after it fills.
struct BrowserCredentialChosenAccount: Equatable, Sendable {
    /// How long after the choice the password step may take it.
    static let lifetime: TimeInterval = 5 * 60

    let credentialID: UUID
    let origin: CredentialOrigin
    let chosenAt: Date
}

struct BrowserCredentialUsernameHint: Equatable, Sendable {
    let origin: CredentialOrigin
    let topLevelOrigin: CredentialOrigin
    let username: String
    let capturedAt: Date
}

/// One form message the core decided on, with where it came from, what a
/// fill would write into, and when the page saw it.
struct BrowserCredentialObservation<FillTarget> {
    let message: BrowserCredentialFormMessage
    let frameOrigin: CredentialOrigin
    let topLevelOrigin: CredentialOrigin
    let fillTarget: FillTarget?
    let decision: CredentialCaptureDecision
    let now: Date
}

/// Owns the short-lived credential state for one retained browser page.
///
/// The generic fill target is intentionally opaque here. WebKit pages use a
/// `WKFrameInfo`, while tests can use a harmless value. The immutable Space ID
/// prevents a prompt from following the app's currently selected Space.
@Observable
@MainActor
final class BrowserCredentialPageState<FillTarget> {
    let spaceID: UUID
    @ObservationIgnored private let core: CrestCore

    private(set) var fillRequest: BrowserCredentialFillRequest?
    private(set) var saveCandidate: BrowserCredentialSaveCandidate?

    /// A candidate the person answered Not Now to, kept while the page stays
    /// on its site, so the key in the address field can offer it again.
    private(set) var heldSaveCandidate: BrowserCredentialSaveCandidate?

    /// The login the page last filled, whose code the next step offers first.
    @ObservationIgnored private(set) var lastFilledCredentialID: UUID?

    /// The login chosen on the username step, for the password step after it,
    /// once and only shortly after.
    @ObservationIgnored private var chosenAccount: BrowserCredentialChosenAccount?

    /// Whether an extension handles passwords in the page's profile, so the
    /// page offers and saves no passwords or codes, though addresses and cards
    /// still fill.
    @ObservationIgnored var passwordsHandledElsewhere = false {
        didSet {
            guard passwordsHandledElsewhere else { return }
            dismissFillRequest()
            dismissSaveCandidate()
            heldSaveCandidate = nil
        }
    }

    /// An address or card a sent form proposed to keep, until the person
    /// answers.
    private(set) var autofillSaveCandidate: BrowserAutofillSaveCandidate?

    /// The latest key the page held back for the fill popup on show.
    private(set) var keyPress: BrowserCredentialKeyPress?

    @ObservationIgnored private var fillTargets: [UUID: FillTarget] = [:]

    /// The form the live request's field belongs to, kept here rather than on
    /// the request itself: a later geometry report has to prove it is about the
    /// same field before it may move the prompt, and the form's ID is the only
    /// name both sides of the bridge agree on.
    @ObservationIgnored private var fillFormID: String?
    @ObservationIgnored private var pendingUsernameHint: BrowserCredentialUsernameHint?
    @ObservationIgnored private var usernameExpirationTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSaveCandidate: BrowserCredentialSaveCandidate?
    @ObservationIgnored private var candidateExpirationTask: Task<Void, Never>?

    init(spaceID: UUID, core: CrestCore) {
        self.spaceID = spaceID
        self.core = core
    }

    /// Applies one validated form message. The portable core decides what
    /// the message means from its redacted facts; the username and password
    /// values stay here. Without a core answer nothing is captured or offered.
    func receive(
        _ message: BrowserCredentialFormMessage,
        frameOrigin: CredentialOrigin,
        topLevelOrigin: CredentialOrigin,
        isMainFrame: Bool,
        fillTarget: FillTarget?
    ) {
        guard let event = message.event.captureEvent else {
            if let key = message.key {
                press(key, from: message, frameOrigin: frameOrigin)
            } else {
                followField(message, frameOrigin: frameOrigin, isMainFrame: isMainFrame)
            }
            return
        }
        let now = Date.now
        let facts = CredentialFormFacts(
            event: event, frameOrigin: frameOrigin, topLevelOrigin: topLevelOrigin, isMainFrame: isMainFrame,
            hasFormID: message.formID != nil, fields: message.fields, focusedField: message.focusedField,
            submission: message.submission, filledUsername: false,
            hasVisiblePasswordField: message.hasVisiblePasswordField, hasFillTarget: fillTarget != nil,
            fieldRectInTopViewport: message.fieldRectInTopViewport)
        guard
            let decision = captureDecision(
                facts, usernameHint: pendingUsernameHint,
                pendingCandidate: message.event.weighsPendingCandidate ? pendingSaveCandidate : nil, now: now)
        else {
            // Fail safe: close any fill prompt this page shows and capture nothing.
            if message.event.closesFillWhenRefused { dismissFillRequest() }
            return
        }
        if decision.clearsUsernameHint { clearUsernameHint() }
        captureAutofill(message, frameOrigin: frameOrigin, topLevelOrigin: topLevelOrigin)
        decision.action.take(
            BrowserCredentialObservation(
                message: message, frameOrigin: frameOrigin, topLevelOrigin: topLevelOrigin, fillTarget: fillTarget,
                decision: decision, now: now),
            on: self)
    }

    /// A form sent from a secure page with an address or card the person
    /// typed proposes to keep it, as the core reads the fields.
    private func captureAutofill(
        _ message: BrowserCredentialFormMessage, frameOrigin: CredentialOrigin, topLevelOrigin: CredentialOrigin
    ) {
        guard message.submission != nil, !message.values.isEmpty, frameOrigin.isSecure, topLevelOrigin.isSecure else {
            return
        }
        let values = message.values.map { AutofillValue(field: $0.key, value: $0.value) }
        guard let proposal = try? core.query(AutofillCapture(fields: message.fields, values: values)),
            proposal.address != nil || proposal.card != nil
        else { return }
        autofillSaveCandidate = BrowserAutofillSaveCandidate(
            id: UUID(),
            address: proposal.address.map {
                var address = $0
                address.id = UUID()
                return address
            },
            card: proposal.card.map {
                var card = $0
                card.id = UUID()
                return card
            })
    }

    func dismissAutofillSaveCandidate() {
        autofillSaveCandidate = nil
    }

    /// A held key answers only the popup on show for the same form and frame.
    private func press(
        _ key: BrowserCredentialPopupKey,
        from message: BrowserCredentialFormMessage,
        frameOrigin: CredentialOrigin
    ) {
        guard let request = fillRequest, request.origin == frameOrigin, message.formID == fillFormID else { return }
        keyPress = BrowserCredentialKeyPress(id: UUID(), key: key)
    }

    /// The form and frame the live request's fields belong to, for releasing
    /// or holding its keys.
    func fillTarget(for requestID: UUID) -> FillTarget? {
        guard fillRequest?.id == requestID else { return nil }
        return fillTargets[requestID]
    }

    /// A geometry report only moves the prompt already on show, and only for
    /// the same form's field, measured in the top page's viewport.
    private func followField(
        _ message: BrowserCredentialFormMessage,
        frameOrigin: CredentialOrigin,
        isMainFrame: Bool
    ) {
        guard isMainFrame || message.fieldRectInTopViewport,
            let request = fillRequest,
            request.fieldRect != nil,
            let formID = message.formID,
            formID == fillFormID,
            request.origin == frameOrigin,
            let fieldRect = message.fieldRect,
            fieldRect != request.fieldRect
        else {
            return
        }
        fillRequest = request.following(fieldRect)
    }

    /// The live request a saved login fills, and where. The login fills only
    /// what its suggestions offer: one kept in a vault of the page's Space
    /// group, saved for the page's site or a website the person added to it.
    func fillContext(
        for requestID: UUID,
        credential: BrowserCredential
    ) throws(BrowserCredentialFillError) -> (request: BrowserCredentialFillRequest, target: FillTarget) {
        guard let request = fillRequest, request.id == requestID, let target = fillTargets[requestID] else {
            throw .requestEnded
        }
        guard fillAllowed(from: .saved, into: request.passwordKind) else { throw .notAllowed }
        guard fills(request.origin, from: credential.descriptor) else { throw .otherSite }
        guard fillVaults.contains(credential.descriptor.spaceID) else { throw .otherSpace }
        return (request, target)
    }

    func generatedPasswordFillContext(
        for requestID: UUID
    ) throws(BrowserCredentialFillError) -> (request: BrowserCredentialFillRequest, target: FillTarget) {
        guard let request = fillRequest, request.id == requestID, let target = fillTargets[requestID] else {
            throw .requestEnded
        }
        guard fillAllowed(from: .generated, into: request.passwordKind) else { throw .notAllowed }
        return (request, target)
    }

    func completeFill(username: String, requestID: UUID, credentialID: UUID? = nil) {
        guard let request = fillRequest, request.id == requestID else { return }
        if let credentialID { lastFilledCredentialID = credentialID }
        // A login chosen where only the username went in fills the password
        // step that follows; one whose password went in is done.
        chosenAccount = credentialID.flatMap { id in
            request.fields.password == nil && request.fields.username != nil
                ? BrowserCredentialChosenAccount(credentialID: id, origin: request.origin, chosenAt: .now) : nil
        }
        let facts = CredentialFormFacts(
            event: .filled, frameOrigin: request.origin, topLevelOrigin: request.topLevelOrigin,
            isMainFrame: request.fieldRect != nil, hasFormID: fillFormID != nil, fields: [], focusedField: nil,
            submission: nil, filledUsername: true, hasVisiblePasswordField: nil, hasFillTarget: true,
            fieldRectInTopViewport: request.fieldRect != nil)
        if let decision = captureDecision(facts, usernameHint: nil, pendingCandidate: nil, now: .now),
            decision.action == .rememberUsername
        {
            rememberUsername(
                username, origin: request.origin, topLevelOrigin: request.topLevelOrigin,
                lifetime: decision.usernameHintLifetime)
        }
        dismissFillRequest()
    }

    func completeGeneratedPasswordFill(requestID: UUID) {
        guard fillRequest?.id == requestID else { return }
        dismissFillRequest()
    }

    /// Whether a login chosen on a username step waits for `origin`'s
    /// password step.
    func awaitsPasswordStep(at origin: CredentialOrigin, now: Date) -> Bool {
        guard let chosenAccount, chosenAccount.origin == origin else { return false }
        return now.timeIntervalSince(chosenAccount.chosenAt) < BrowserCredentialChosenAccount.lifetime
    }

    /// Lets go of the login chosen on a username step, so no password step
    /// after it fills by itself.
    func forgetChosenAccount() {
        chosenAccount = nil
    }

    func dismissFillRequest() {
        fillFormID = nil
        keyPress = nil
        guard let request = fillRequest else { return }
        fillTargets[request.id] = nil
        fillRequest = nil
    }

    func dismissSaveCandidate() {
        pendingSaveCandidate = nil
        candidateExpirationTask?.cancel()
        candidateExpirationTask = nil
        saveCandidate = nil
    }

    /// Puts the candidate on show away for now, keeping it for the address
    /// field's key.
    func holdSaveCandidate() {
        let candidate = saveCandidate
        dismissSaveCandidate()
        heldSaveCandidate = candidate
    }

    /// Shows the held candidate again, as one the person just asked to save.
    func reofferHeldSaveCandidate() {
        guard let held = heldSaveCandidate else { return }
        heldSaveCandidate = nil
        dismissFillRequest()
        dismissSaveCandidate()
        saveCandidate = held.reoffered(at: .now)
    }

    func didChangeTopLevelURL(to url: URL?) {
        let currentOrigin = url.flatMap(CredentialOrigin.init(url:))
        if let held = heldSaveCandidate, currentOrigin != held.topLevelOrigin {
            heldSaveCandidate = nil
        }
        guard let hint = pendingUsernameHint,
            let currentOrigin,
            currentOrigin != hint.topLevelOrigin
        else { return }
        clearUsernameHint()
    }

    func didStartNavigation() {
        dismissFillRequest()
    }

    func webContentProcessDidTerminate() {
        reset()
    }

    func reset() {
        dismissFillRequest()
        dismissSaveCandidate()
        autofillSaveCandidate = nil
        heldSaveCandidate = nil
        chosenAccount = nil
        clearUsernameHint()
    }

    private func rememberUsername(
        _ username: String,
        origin: CredentialOrigin,
        topLevelOrigin: CredentialOrigin,
        lifetime: TimeInterval
    ) {
        let hint = BrowserCredentialUsernameHint(
            origin: origin,
            topLevelOrigin: topLevelOrigin,
            username: username,
            capturedAt: .now
        )
        pendingUsernameHint = hint
        usernameExpirationTask?.cancel()
        usernameExpirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled,
                self?.pendingUsernameHint?.capturedAt == hint.capturedAt
            else { return }
            self?.pendingUsernameHint = nil
            self?.usernameExpirationTask = nil
        }
    }

    /// What one form observation does to the page's credential state. Nil
    /// when the core refuses the facts; the caller then captures and offers
    /// nothing. Only the facts cross: the username and password stay here.
    private func captureDecision(
        _ facts: CredentialFormFacts,
        usernameHint: BrowserCredentialUsernameHint?,
        pendingCandidate: BrowserCredentialSaveCandidate?,
        now: Date
    ) -> CredentialCaptureDecision? {
        let capture = CredentialCapture(
            facts: facts,
            hint: usernameHint.map {
                CredentialUsernameHint(
                    origin: $0.origin, topLevelOrigin: $0.topLevelOrigin,
                    capturedAt: $0.capturedAt.timeIntervalSince1970)
            },
            pending: pendingCandidate.map {
                CredentialPendingCandidate(origin: $0.origin, submittedAt: $0.submittedAt.timeIntervalSince1970)
            },
            now: now.timeIntervalSince1970)
        guard let decision = try? core.query(capture), decision.candidateLifetime > 0, decision.usernameHintLifetime > 0
        else { return nil }
        return decision
    }

    /// Whether a fill may take a saved credential or a generated password into
    /// a field of this kind. A core that refuses fills nothing.
    private func fillAllowed(from source: CredentialFillSource, into passwordKind: CredentialPasswordKind) -> Bool {
        (try? core.query(CredentialFill(source: source, passwordKind: passwordKind)))?.isAllowed ?? false
    }

    /// Whether a password saved for `descriptor`'s site, or for a website the
    /// person added to it, fills a page at `origin`, as the core reads each.
    private func fills(_ origin: CredentialOrigin, from descriptor: CredentialDescriptor) -> Bool {
        descriptor.origins.contains(origin)
            || ((try? core.fills(origin, from: descriptor.origins))?.contains(true) ?? false)
    }

    /// The Spaces whose vaults the page's suggestions come from, as the core
    /// names them: its group's, the primary's first, or its own alone. The
    /// page's credential switch, not this, decides whether it fills at all.
    private var fillVaults: [UUID] {
        guard let workspace = core.state.workspaces.values.first(where: { $0.spaces.model(spaceID) != nil }),
            let access = try? core.query(
                CredentialAccess(workspaceID: workspace.id, spaceID: spaceID, use: .read, origin: nil))
        else { return [spaceID] }
        return access.vaults
    }

    /// The username the core chose: the form's own, or the remembered one.
    /// A change of password that named no account has none yet; the saved
    /// login holding its current password names it when the save is planned.
    private func username(
        from source: CredentialUsernameSource,
        explicitUsername: String?
    ) -> String? {
        switch source {
        case .explicit: explicitUsername
        case .hint: pendingUsernameHint?.username
        case .currentPassword: ""
        case .none: nil
        }
    }

    private func clearUsernameHint() {
        usernameExpirationTask?.cancel()
        usernameExpirationTask = nil
        pendingUsernameHint = nil
    }
}

// MARK: - Actions - Capture

extension BrowserCredentialPageState: CredentialCapturePerformer {
    func ignore(_ observation: BrowserCredentialObservation<FillTarget>) {}

    func rememberUsername(_ observation: BrowserCredentialObservation<FillTarget>) {
        guard let username = observation.message.value(at: observation.decision.form.username) else { return }
        rememberUsername(
            username, origin: observation.frameOrigin, topLevelOrigin: observation.topLevelOrigin,
            lifetime: observation.decision.usernameHintLifetime)
    }

    func dismissFill(_ observation: BrowserCredentialObservation<FillTarget>) {
        dismissFillRequest()
    }

    func offerFill(_ observation: BrowserCredentialObservation<FillTarget>) {
        let message = observation.message
        let decision = observation.decision
        let form = decision.form
        // An extension that handles passwords keeps them and codes to itself.
        guard
            (decision.passwordKind != nil || decision.codeFields != nil) && !passwordsHandledElsewhere
                || decision.autofill != nil,
            let formID = message.formID,
            let fillTarget = observation.fillTarget
        else { return }
        // A code request names no password; its kind only stands in.
        let passwordKind = decision.passwordKind ?? .current
        // The password step after a username step where the person chose a
        // login takes that login, on the same site and shortly after; a
        // second focus in the same form keeps it.
        let takesPassword =
            decision.passwordKind == .current && decision.codeFields == nil && form.currentPassword != nil
        let waiting = takesPassword && awaitsPasswordStep(at: observation.frameOrigin, now: observation.now)
        let chosen =
            waiting
            ? chosenAccount?.credentialID
            : takesPassword && fillFormID == formID ? fillRequest?.chosenCredentialID : nil
        if waiting { chosenAccount = nil }
        // A hidden username field is the page's own record; a fill leaves it be.
        let usernameField = message.field(at: form.username)?.isVisible == true ? form.username : nil
        let request = BrowserCredentialFillRequest(
            id: UUID(),
            origin: observation.frameOrigin,
            topLevelOrigin: observation.topLevelOrigin,
            usernameHint: username(
                from: decision.usernameSource, explicitUsername: message.value(at: form.username)),
            passwordKind: passwordKind,
            isCrossOriginFrame: decision.isCrossOriginFrame,
            requestedAt: observation.now,
            fieldRect: decision.anchorsToField ? message.fieldRect : nil,
            fields: BrowserCredentialFillFields(
                username: usernameField, password: form.currentPassword, newPasswords: form.newPasswords),
            isQuietWithoutLogins: decision.quietWithoutLogins,
            // A new password follows the rules of the field it goes into,
            // even when the username field beside it asked for it.
            requirements: message.field(at: passwordKind == .new ? form.newPasswords.first : message.focusedField).map {
                PasswordRequirements(minLength: $0.minLength, maxLength: $0.maxLength, rules: $0.passwordRules)
            } ?? .none,
            codeFields: decision.codeFields,
            autofill: decision.autofill.flatMap { section in
                message.focusedField.map { BrowserAutofillOffer(section: section, fields: message.fields, focused: $0) }
            },
            chosenCredentialID: chosen
        )
        if let previousRequest = fillRequest {
            fillTargets[previousRequest.id] = nil
        }
        fillTargets[request.id] = fillTarget
        fillFormID = formID
        // A key held for the popup before this one, such as the press that
        // closed it on the way to this field, isn't this one's.
        keyPress = nil
        fillRequest = request
    }

    /// Keeps the password the form sent as a candidate, once every new
    /// password field agrees with it.
    func captureCandidate(_ observation: BrowserCredentialObservation<FillTarget>) {
        guard !passwordsHandledElsewhere else { return }
        let message = observation.message
        let decision = observation.decision
        let form = decision.form
        guard
            let username = username(
                from: decision.usernameSource, explicitUsername: message.value(at: form.username)),
            let password = message.value(at: form.keptPassword),
            let passwordKind = decision.passwordKind,
            form.newPasswords.allSatisfy({ message.value(at: $0) == password })
        else { return }
        dismissSaveCandidate()
        let candidate = BrowserCredentialSaveCandidate(
            id: UUID(),
            origin: observation.frameOrigin,
            topLevelOrigin: observation.topLevelOrigin,
            username: username,
            password: password,
            passwordKind: passwordKind,
            isCrossOriginFrame: decision.isCrossOriginFrame,
            submittedAt: observation.now,
            currentPassword: decision.usernameSource == .currentPassword ? message.value(at: form.currentPassword) : nil
        )
        dismissFillRequest()
        clearUsernameHint()
        heldSaveCandidate = nil
        pendingSaveCandidate = candidate
        let lifetime = decision.candidateLifetime
        candidateExpirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled, let self else { return }
            if self.pendingSaveCandidate?.id == candidate.id {
                self.pendingSaveCandidate = nil
            }
            if self.saveCandidate?.id == candidate.id {
                self.saveCandidate = nil
            }
            self.candidateExpirationTask = nil
        }
    }

    func offerSave(_ observation: BrowserCredentialObservation<FillTarget>) {
        guard let candidate = pendingSaveCandidate else { return }
        pendingSaveCandidate = nil
        saveCandidate = candidate
    }

    func keepPending(_ observation: BrowserCredentialObservation<FillTarget>) {}

    func discardPending(_ observation: BrowserCredentialObservation<FillTarget>) {
        pendingSaveCandidate = nil
    }
}

/// Why a chosen login, or a value Crest made, didn't go into the page, with
/// what the popup tells the person.
struct BrowserCredentialFillError: Error, Sendable {
    // MARK: - Static Variables

    /// The popup's request ended before the fill: the page moved focus to
    /// another form, loaded another page, or the person typed.
    static let requestEnded = BrowserCredentialFillError(
        name: "requestEnded", message: "The page moved on before Crest could fill it. Choose the field again.")
    /// Passwords are off for the page, or the field takes no password of this
    /// kind, as a new password field takes no saved one.
    static let notAllowed = BrowserCredentialFillError(
        name: "notAllowed", message: "Crest can’t fill a password into this field.")
    /// The login is saved for none of the page's sites.
    static let otherSite = BrowserCredentialFillError(
        name: "otherSite", message: "That password isn’t saved for this website.")
    /// The login is kept in a Space whose passwords the page's Space doesn't
    /// share.
    static let otherSpace = BrowserCredentialFillError(
        name: "otherSpace", message: "That password is saved in a Space this page can’t use.")
    /// The login was deleted after the popup listed it.
    static let unavailable = BrowserCredentialFillError(
        name: "unavailable", message: "That password is no longer available.")
    /// The login's password couldn't be read back from where it's kept.
    static let unreadable = BrowserCredentialFillError(
        name: "unreadable", message: "Crest couldn’t read this password.")
    /// The page took away, rebuilt or disabled the fields between the choice
    /// and the fill.
    static let formChanged = BrowserCredentialFillError(
        name: "formChanged", message: "The form changed before Crest could fill it.")
    /// The document holding the form went away, as a reload or a closed
    /// frame takes it.
    static let pageGone = BrowserCredentialFillError(
        name: "pageGone", message: "The form’s page closed or reloaded before Crest could fill it.")

    // MARK: - Variables

    private let name: String
    let message: LocalizedStringResource

    // MARK: - Actions - Messages

    /// What a popup says for a fill that threw `error`: its reason, or that
    /// Crest couldn't fill the form.
    static func message(for error: any Error) -> LocalizedStringResource {
        (error as? BrowserCredentialFillError)?.message ?? "Crest couldn’t fill this form."
    }
}

extension BrowserCredentialFillError: Equatable {
    static func == (lhs: BrowserCredentialFillError, rhs: BrowserCredentialFillError) -> Bool {
        lhs.name == rhs.name
    }
}

extension BrowserCredentialFillError: LocalizedError {
    var errorDescription: String? { String(localized: message) }
}
