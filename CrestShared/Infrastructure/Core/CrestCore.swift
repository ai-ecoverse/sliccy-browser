import CrestCoreABI
import Foundation
import Observation
import Synchronization

// MARK: - Types

/// An intent from the cloud transport committed, and the drain that brought
/// what it changed has landed.
struct CloudIntentDelivered: FollowedEvent {}

/// Holds the answer the core hands `crest_engine_ask`'s callback, borrowed for
/// the call.
final class EngineAnswer {
    var bytes: [UInt8]?
}

/// The app's one connection to the core's typed application API.
///
/// `send` runs an intent and applies the changes it caused to `state` before
/// returning them, so a caller reads the new state straight away. The core
/// answers any changes still pending first, so an older change never lands
/// after a newer one. A rule that
/// refuses an intent or a query throws its `Rejection`. Every other failure is
/// a build bug (a core and a Swift client built from different contracts) and
/// stops the app with a message naming the status.
///
/// `query` may be called from any thread: it reads only the immutable handle,
/// and a query never changes the core's state or `state`. Intents stay on the
/// main actor, except the cloud transport's, which `deliver` sends from the
/// transport's own thread.
///
/// Changes the core starts itself, such as a finished save or a cloud merge,
/// arrive through a payload-free wake that hops to the main queue and drains
/// them, at most once per main-queue turn.
@MainActor
@Observable
final class CrestCore {
    // MARK: - Types

    /// The callers that hear one kind of thing the core did, each for as long
    /// as its owner lives. It is a class, so a follower that sends an intent
    /// or follows again while it hears one reaches the same list safely.
    @MainActor
    final class Followers<Event> {
        /// One registration, which lasts as long as its owner.
        private struct Follower {
            weak var owner: AnyObject?
            let handler: @MainActor (Event) -> Void
        }

        private var followers: [Follower] = []

        /// Adds `handler` for as long as `owner` lives.
        func follow(_ owner: AnyObject, _ handler: @escaping @MainActor (Event) -> Void) {
            followers.removeAll { $0.owner == nil }
            followers.append(Follower(owner: owner, handler: handler))
        }

        /// Hands each of `events`, in order, to every follower alive when it
        /// starts. A follower added meanwhile hears the next events.
        func send(_ events: [Event]) {
            followers.removeAll { $0.owner == nil }
            let alive = followers
            for event in events {
                for follower in alive { follower.handler(event) }
            }
        }
    }

    /// A core that opened its library and that no `CrestCore` has taken yet.
    /// Exactly one takes it.
    struct Opened: Sendable {
        fileprivate let handle: UInt64
        fileprivate let storageDirectory: URL?
    }

    // MARK: - Variables

    /// The read model. Only the changes the core returns update it.
    let state = CoreState()
    /// The engines this core hosts pages on, which the composition registers.
    @ObservationIgnored private(set) lazy var engines = Engines(core: self)
    /// Shows the person the questions the core asks, one at a time in each window.
    @ObservationIgnored private(set) lazy var questions = BrowserQuestionLine(core: self)
    /// Where the core keeps its library; nil when it keeps everything in
    /// memory.
    let storageDirectory: URL?
    /// Called for each save the core started itself and could not finish.
    @ObservationIgnored var storageFailureHandler: ((StorageFailure) -> Void)?
    /// Called each time the core staged the session's edits in its sync
    /// journal, so the cloud transport can schedule an upload.
    @ObservationIgnored var syncJournalChangeHandler: (() -> Void)?
    @ObservationIgnored nonisolated let handle: UInt64
    @ObservationIgnored private let wake = CoreWakeRelay()
    /// Who hears each kind of event, by its type.
    @ObservationIgnored private var followers: [ObjectIdentifier: AnyObject] = [:]
    /// Callers waiting for a revision to reach disk. A drain resumes them.
    @ObservationIgnored var saveWaiters: [(revision: Int64, continuation: CheckedContinuation<Void, Never>)] = []
    /// What waits for the answer to each request, by the request's ID. It hears
    /// nil when the core refuses the request.
    @ObservationIgnored private var requestWaiters: [UUID: @MainActor ((any RequestAnswer)?) -> Void] = [:]
    /// Whether the app prepares to quit, or quits: a quit asked for that the
    /// core has not refused. No window closes on request meanwhile.
    @ObservationIgnored private(set) var isQuitting = false
    // A test hook: Debug builds, and CI's Release test build, which alone passes CREST_TEST_FIXTURES.
    #if DEBUG || CREST_TEST_FIXTURES
        /// Hears each batch of changes once `state` has applied it, so a test
        /// can apply the same batch again.
        @ObservationIgnored var batchApplied: (([Change]) -> Void)?
    #endif

    // MARK: - Initializers

    /// A memory-only core. Nothing it holds is saved.
    convenience init() {
        do {
            try self.init(configuration: AppConfiguration(storageDirectory: nil))
        } catch {
            preconditionFailure("A memory-only core refused to open: \(error). Rebuild the core.")
        }
    }

    /// A core configured once, at creation. With a storage directory the core
    /// opens the session file there; it throws the rejection naming why that
    /// file cannot be used.
    convenience init(configuration: AppConfiguration) throws(Rejection) {
        try self.init(Self.open(configuration))
    }

    /// Takes the core `open` answered with.
    init(_ opened: Opened) throws(Rejection) {
        handle = opened.handle
        storageDirectory = opened.storageDirectory
        wake.core = self
        state.favicons.takePageImage = { [weak self] in self?.engines.takeIcon(of: $0) }
        let installed = crest_app_set_wake(handle, relayCoreWake, Unmanaged.passUnretained(wake).toOpaque())
        guard installed == CREST_OK else { Self.buildBug(installed, "set its wake callback") }
        state.enginePreferences = try query(GetEnginePreferences())
        state.agentPreferences = try query(GetAgentPreferences())
        state.filterLists = try query(GetFilterLists())
        state.blockingSites = try query(GetSiteContentBlocking())
        let catalog = SettingsCatalog()
        state.settingsCatalog = try query(catalog)
        follow(catalog, owner: self) { [weak self] in
            guard let self, let refreshed = try? self.query(catalog),
                refreshed != self.state.settingsCatalog
            else { return }
            self.state.settingsCatalog = refreshed
        }
    }

    /// Opens a core configured once, on any thread. With a storage directory
    /// it opens the library there, moving an older session file into it when
    /// there is one; it throws the rejection naming why that library cannot be
    /// used.
    nonisolated static func open(_ configuration: AppConfiguration) throws(Rejection) -> Opened {
        var writer = WireWriter()
        configuration.encode(into: &writer)
        var handle: UInt64 = 0
        var refusal = crest_buffer_t()
        let status = CoreCodec.fingerprint.withUnsafeBufferPointer { fingerprint in
            writer.bytes.withUnsafeBufferPointer { settings in
                crest_app_create(
                    fingerprint.baseAddress, fingerprint.count, settings.baseAddress, settings.count, &handle, &refusal)
            }
        }
        defer { crest_buffer_free(&refusal) }
        switch status {
        case CREST_OK:
            return Opened(
                handle: handle,
                storageDirectory: configuration.storageDirectory.map { URL(fileURLWithPath: $0, isDirectory: true) })
        case CREST_REJECTED:
            throw Self.rejection(in: refusal)
        default:
            Self.buildBug(status, "create the core")
        }
    }

    deinit {
        // No wake may reach the relay once the core is gone.
        crest_app_set_wake(handle, nil, nil)
        crest_app_destroy(handle)
    }

    // MARK: - Actions - Intents

    /// Runs one intent and returns the changes it caused, already applied to
    /// `state`. An intent that does not apply to the current state returns none.
    @discardableResult
    func send(_ intent: some Intent) throws(Rejection) -> [Change] {
        var writer = WireWriter()
        intent.encodeIntent(into: &writer)
        var reader = try call(crest_app_dispatch, writer, "send \(type(of: intent))")
        let changes = Self.decodeChanges(from: &reader, "\(type(of: intent))")
        apply(changes)
        return changes
    }

    // MARK: - Actions - Closing

    /// Asks the core to prepare the close `request` asks for, and calls
    /// `completion` once it ends: whether every page it covers may go and, for
    /// a quit, whether the person agreed to stop downloads in progress. A
    /// request the core refuses, such as one made while another preparation is
    /// under way, answers false at once, or hands `refused` the rule that
    /// refused it when there is one to hear it.
    func prepareToClose(
        _ request: some CloseRequest, refused: (@MainActor (Rejection) -> Void)? = nil,
        completion: @escaping @MainActor (Bool) -> Void
    ) {
        let quits = request.quits
        if quits { isQuitting = true }
        requestWaiters[request.requestID] = { [weak self] answer in
            let allowed = (answer as? CloseReady)?.allowed ?? false
            if quits, !allowed { self?.isQuitting = false }
            completion(allowed)
        }
        do {
            try send(request)
        } catch {
            let waiter = requestWaiters.removeValue(forKey: request.requestID)
            guard let refused else {
                waiter?(nil)
                return
            }
            if quits { isQuitting = false }
            refused(error)
        }
    }

    /// Erases what every registered engine keeps for a profile, as `request`
    /// asks, and answers whether each of them erased all of it. A request the
    /// core refuses erases nothing.
    func deleteData(_ request: some DataDeletionRequest) async -> Bool {
        await answer(DataDeleted.self, to: request, id: request.requestID)?.deleted ?? false
    }

    /// The sites that keep data in a profile on every registered engine, as
    /// `request` asks, or nil when the core refuses it.
    func readWebsiteData(_ request: ReadWebsiteData) async -> WebsiteDataRead? {
        await answer(WebsiteDataRead.self, to: request, id: request.requestID)
    }

    // MARK: - Actions - Content blocking

    /// Shows again what the person blocked on a site, as `request` asks, and
    /// returns once the filters of the engine it names no longer hide it.
    func unblockElements(_ request: UnblockElements) async {
        _ = await answer(ElementsUnblocked.self, to: request, id: request.requestID)
    }

    // MARK: - Actions - Answers

    /// Sends `request` and returns the answer that names `id` once the core
    /// gives it, or nil when the core refuses the request.
    private func answer<Answer: RequestAnswer>(
        _ kind: Answer.Type, to request: some Intent, id: UUID
    ) async -> Answer? {
        await withCheckedContinuation { continuation in
            requestWaiters[id] = { continuation.resume(returning: $0 as? Answer) }
            do {
                try send(request)
            } catch {
                requestWaiters.removeValue(forKey: id)?(nil)
            }
        }
    }

    /// Hands each answer to what waits for it.
    private func resume(with answers: [some RequestAnswer]) {
        for answer in answers { requestWaiters.removeValue(forKey: answer.requestID)?(answer) }
    }

    // MARK: - Actions - Cloud sync

    /// Runs one intent from the cloud transport on the calling thread, which
    /// the app keeps off the main thread: the core computes it there and takes
    /// its lock only to commit. It is on disk with its journal when this
    /// returns. What it changed reaches `state` through the wake and the drain
    /// after it, as one batch; then whoever follows cloud deliveries hears it.
    /// Answers the receipts the core answered, none of which change `state`.
    /// Throws the rule that refused it or the save that failed; either changed
    /// nothing.
    @discardableResult
    nonisolated func deliver(_ intent: some CloudSyncIntent) throws(Rejection) -> [Change] {
        var writer = WireWriter()
        intent.encodeIntent(into: &writer)
        var reader = try call(crest_app_dispatch, writer, "send \(type(of: intent))")
        let receipts = Self.decodeChanges(from: &reader, "\(type(of: intent))")
        // The wake queued the drain that brings what the intent changed before
        // the core answered, so this runs after it.
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated { tell([CloudIntentDelivered()]) }
        }
        return receipts
    }

    /// Runs one intent from the cloud transport about its own state on this
    /// device, on the calling thread, which the app keeps off the main thread.
    /// It is on disk when this returns. Answers the state it left, the merge
    /// `BeginCloudMerge` began and what the session took of the records that
    /// waited; none of them changes `state`. What the session took reaches it as
    /// a cloud delivery does; see `deliver`. Throws the rule
    /// that refused it or the save that failed; either changed nothing.
    @discardableResult
    nonisolated func transport(_ intent: some CloudTransportIntent) throws(Rejection) -> [Change] {
        var writer = WireWriter()
        intent.encodeIntent(into: &writer)
        var reader = try call(crest_app_dispatch, writer, "send \(type(of: intent))")
        let receipts = Self.decodeChanges(from: &reader, "\(type(of: intent))")
        if CloudTransportReceipts(receipts).taken != nil {
            DispatchQueue.main.async { [self] in
                MainActor.assumeIsolated { tell([CloudIntentDelivered()]) }
            }
        }
        return receipts
    }

    /// Returns once every sync stage the core queued before the call has
    /// committed, failed or been superseded, without waiting out a coalescing
    /// delay. The wait runs off the main thread, which stays free meanwhile.
    nonisolated func settleSync() async {
        await Task.detached(priority: .utility) { [handle] in
            let status = crest_app_settle_sync(handle)
            guard status == CREST_OK else { Self.buildBug(status, "settle its sync stages") }
        }.value
    }

    // MARK: - Actions - Queries

    nonisolated func query<Question: Query>(_ query: Question) throws(Rejection) -> Question.Answer {
        var writer = WireWriter()
        query.encodeQuery(into: &writer)
        var reader = try call(crest_app_query, writer, "answer \(Question.self)")
        do {
            let answer = try Question.decodeAnswer(from: &reader)
            try reader.finish()
            return answer
        } catch {
            preconditionFailure("The core's answer to \(Question.self) does not decode (\(error)). Rebuild the core.")
        }
    }

    /// Answers, without a core, a query that reads no state: `SamePage`,
    /// `LanguagesMatching`, `TranslationChoice`, or `ResolveAddress` without a
    /// workspace. Any other query is a build bug, since only a core answers it.
    nonisolated static func answer<Question: Query>(_ query: Question) throws(Rejection) -> Question.Answer {
        var writer = WireWriter()
        query.encodeQuery(into: &writer)
        var buffer = crest_buffer_t()
        let status = CoreCodec.fingerprint.withUnsafeBufferPointer { fingerprint in
            writer.bytes.withUnsafeBufferPointer {
                crest_core_answer(fingerprint.baseAddress, fingerprint.count, $0.baseAddress, $0.count, &buffer)
            }
        }
        defer { crest_buffer_free(&buffer) }
        switch status {
        case CREST_OK: break
        case CREST_REJECTED: throw rejection(in: buffer)
        default: buildBug(status, "answer \(Question.self) without a core")
        }
        var reader = WireReader(buffer.bytes.map { Array(UnsafeBufferPointer(start: $0, count: buffer.length)) } ?? [])
        do {
            let answer = try Question.decodeAnswer(from: &reader)
            try reader.finish()
            return answer
        } catch {
            preconditionFailure("The core's answer to \(Question.self) does not decode (\(error)). Rebuild the core.")
        }
    }

    // MARK: - Actions - Changes

    /// Calls `handler` with each event of one kind, in order: a change, or what
    /// a batch did as a whole, once `state` has applied its whole batch. The
    /// registration lasts as long as `owner`.
    func follow<Event: FollowedEvent>(
        _ kind: Event.Type, owner: AnyObject, _ handler: @escaping @MainActor (Event) -> Void
    ) {
        followers(of: kind).follow(owner, handler)
    }

    /// Calls the follower after a whole batch that can refresh its query.
    func follow<Question: Query>(
        _ question: Question, owner: AnyObject, refresh: @escaping @MainActor () -> Void
    ) {
        followers(of: [Change].self).follow(owner) { changes in
            if changes.contains(where: question.isRefreshed(by:)) { refresh() }
        }
    }

    /// Starts showing the questions the core asks the person in its windows.
    func showQuestions() {
        _ = questions
    }

    /// Shows `host` each question the core asks the person and closes each
    /// one that no longer waits, in order, once its batch is applied. The
    /// registration lasts as long as `host`.
    func followPrompts(_ host: some CorePromptHost) {
        followers(of: (any CorePromptChange).self).follow(host) { [weak host] prompt in
            guard let host else { return }
            prompt.present(on: host)
        }
    }

    private func followers<Event>(of kind: Event.Type) -> Followers<Event> {
        let key = ObjectIdentifier(kind)
        if let known = followers[key] as? Followers<Event> { return known }
        let made = Followers<Event>()
        followers[key] = made
        return made
    }

    /// Hands `events`, in order, to those who follow their kind.
    private func tell<Event>(_ events: [Event]) {
        guard !events.isEmpty else { return }
        followers(of: Event.self).send(events)
    }

    /// Applies the changes the core started itself since the last drain, then
    /// answers the callers waiting for them. Answers the changes it applied.
    @discardableResult
    func drain() -> [Change] {
        var buffer = crest_buffer_t()
        let status = crest_app_drain(handle, &buffer)
        defer { crest_buffer_free(&buffer) }
        guard status == CREST_OK else { Self.buildBug(status, "drain its changes") }
        let length = buffer.length
        var reader = WireReader(buffer.bytes.map { Array(UnsafeBufferPointer(start: $0, count: length)) } ?? [])
        let changes = Self.decodeChanges(from: &reader, "its own work")
        apply(changes)
        resumeSaveWaiters()
        return changes
    }

    /// Applies one batch to `state`, in order, then tells those who follow what
    /// it did, one kind at a time in the order written here. Each change notes
    /// in the batch what it tells them.
    private func apply(_ changes: [Change]) {
        var batch = CoreChangeBatch()
        for change in changes { change.apply(to: self, in: &batch) }
        state.finishBatch()
        // Profile notifications have no live page to withdraw them when a
        // Space locks, disappears, or changes its permission choices.
        if batch.notificationAccessChanged { tell([NotificationAccessChanged()]) }
        if !batch.pageRecords.isEmpty { tell([batch.pageRecords]) }
        tell(batch.take(SitePermissionsChanged.self))
        tell(batch.take(SiteZoomChanged.self))
        tell(batch.take(AppPreferencesChanged.self))
        tell(batch.take((any CorePromptChange).self))
        tell(batch.take(DownloadUpdated.self))
        tell(batch.take(DownloadStarted.self))
        tell(batch.take(PageUnloaded.self))
        tell(batch.take(TabPagePutAway.self))
        tell(batch.take(TabPagesDismissed.self))
        // The page's owner hosts it on its new engine before anyone hears it moved.
        if !batch.movedPages.isEmpty { engines.pagesMoved(batch.movedPages) }
        tell(batch.take(ProtectedMediaOffered.self))
        tell(batch.take(PageDocumentChanged.self))
        tell(batch.take(MediaSessionsChanged.self))
        tell(batch.take(OfferedPageAdopted.self))
        tell(batch.take(TabsOpened.self))
        tell(batch.take(WindowBroughtForward.self))
        tell(batch.take(OfferedWindowAdopted.self))
        tell(batch.take(TransientPageIconFound.self))
        tell(batch.take(TransientPageClosed.self))
        tell(batch.take(PlatformActionRequested.self))
        if let appearance = batch.deviceAppearance { tell([appearance]) }
        if !changes.isEmpty { tell([changes]) }
        #if DEBUG || CREST_TEST_FIXTURES
            batchApplied?(changes)
        #endif
        // Last, because a waiter may send the intent its close was waiting for.
        resume(with: batch.take(CloseReady.self))
        resume(with: batch.take(DataDeleted.self))
        resume(with: batch.take(WebsiteDataRead.self))
        resume(with: batch.take(ElementsUnblocked.self))
        assert(batch.isTold, "A change noted an event that CrestCore.apply tells no one. Add its kind to the order.")
    }

    /// Tells the core the main queue finished the turn a wake's drain followed,
    /// so the work it queued behind that turn, such as a sync stage, may start.
    func endTurn() {
        let status = crest_app_end_turn(handle)
        guard status == CREST_OK else { Self.buildBug(status, "end the main queue's turn") }
    }

    nonisolated private static func decodeChanges(from reader: inout WireReader, _ source: @autoclosure () -> String)
        -> [Change]
    {
        do {
            let count = try reader.readCount()
            var decoded: [Change] = []
            decoded.reserveCapacity(count)
            for _ in 0..<count { decoded.append(try Change(from: &reader)) }
            try reader.finish()
            return decoded
        } catch {
            preconditionFailure("The core's changes for \(source()) do not decode (\(error)). Rebuild the core.")
        }
    }

    // MARK: - Actions - Boundary

    private typealias Entry = (UInt64, UnsafePointer<UInt8>?, Int, UnsafeMutablePointer<crest_buffer_t>?) ->
        crest_status_t

    /// Calls one entry point and returns a reader over its answer, or throws
    /// the rejection it answered instead.
    nonisolated private func call(
        _ entry: Entry, _ writer: WireWriter, _ action: @autoclosure () -> String
    ) throws(Rejection) -> WireReader {
        var buffer = crest_buffer_t()
        let status = writer.bytes.withUnsafeBufferPointer { entry(handle, $0.baseAddress, $0.count, &buffer) }
        defer { crest_buffer_free(&buffer) }
        switch status {
        case CREST_OK:
            return WireReader(buffer.bytes.map { Array(UnsafeBufferPointer(start: $0, count: buffer.length)) } ?? [])
        case CREST_REJECTED:
            throw Self.rejection(in: buffer)
        default:
            Self.buildBug(status, action())
        }
    }

    /// The one rejection a refused call left in `buffer`.
    nonisolated static func rejection(in buffer: crest_buffer_t) -> Rejection {
        let length = buffer.length
        var reader = WireReader(buffer.bytes.map { Array(UnsafeBufferPointer(start: $0, count: length)) } ?? [])
        do {
            let rejection = try Rejection(from: &reader)
            try reader.finish()
            return rejection
        } catch {
            preconditionFailure("The core's rejection does not decode (\(error)). Rebuild the core.")
        }
    }

    nonisolated static func buildBug(_ status: crest_status_t, _ action: String) -> Never {
        let name =
            switch status {
            case CREST_INVALID_MESSAGE: "INVALID_MESSAGE"
            case CREST_INVALID_HANDLE: "INVALID_HANDLE"
            case CREST_VERSION_MISMATCH: "VERSION_MISMATCH"
            case CREST_INTERNAL_ERROR: "INTERNAL_ERROR"
            case CREST_INVALID_ARGUMENT: "INVALID_ARGUMENT"
            case CREST_LIMIT_EXCEEDED: "LIMIT_EXCEEDED"
            default: "status \(status)"
            }
        preconditionFailure(
            "The core could not \(action): \(name). The app and its core were built from different contracts; rebuild both."
        )
    }
}

/// Carries the core's wake from whichever thread published a change to one
/// drain on the main queue, which also ends the main queue's turn for the
/// core. A wake that finds a drain already queued adds nothing.
private final class CoreWakeRelay: Sendable {
    nonisolated(unsafe) weak var core: CrestCore?
    private let isScheduled = Atomic<Bool>(false)

    func schedule() {
        guard !isScheduled.exchange(true, ordering: .acquiringAndReleasing) else { return }
        DispatchQueue.main.async { [self] in
            isScheduled.store(false, ordering: .releasing)
            MainActor.assumeIsolated {
                core?.drain()
                core?.endTurn()
            }
        }
    }
}

/// The core's wake callback. It runs on the core thread that published a
/// change, outside every core lock, so it only schedules the drain.
private func relayCoreWake(_ context: UnsafeMutableRawPointer?) {
    guard let context else { return }
    Unmanaged<CoreWakeRelay>.fromOpaque(context).takeUnretainedValue().schedule()
}
