import CloudKit
import Foundation

/// Runs CloudKit's sync engine over the journal of the session the core keeps
/// in its file. It never reads the journal itself: it asks the core which
/// records wait to upload and for the ones each batch carries, sends the
/// core what the cloud sent and saved as intents, and hears what changed
/// through the core's wake, never through their answers. The core also keeps
/// the transport's own state in its device store: the engine's saved cursor,
/// each record's server fields, and when a full pull, an account decision or
/// this device's overwrite holds; `transport` is what it last answered. Every
/// call into the core runs off the main thread.
actor BrowserCloudSyncEngine {
    private let database: @Sendable () -> CKDatabase
    private let core: CrestCore
    private let codec: BrowserCloudRecordCodec
    private let report: @Sendable (BrowserCloudTransportNews) async -> Void
    private var transport: CloudTransportState
    private var engine: CKSyncEngine?
    private var eventFailureDescription: String?
    private var isPullingSnapshot = false
    private var isStopped = false

    init(
        configuration: BrowserCloudSyncConfiguration,
        core: CrestCore,
        report: @escaping @Sendable (BrowserCloudTransportNews) async -> Void
    ) throws {
        self.codec = BrowserCloudRecordCodec(zoneName: configuration.zoneName)
        self.database = {
            CKContainer(identifier: configuration.containerIdentifier).privateCloudDatabase
        }
        self.core = core
        self.report = report
        transport = try core.query(CloudTransport())
    }

    func start() async {
        isStopped = false
        guard !transport.awaitsAccountDecision else {
            await report(.pausedForAccountConfirmation)
            return
        }
        do {
            // An overwrite whose records all uploaded before the last launch
            // ended no longer holds.
            try await send(SettleCloudOverwrite())
        } catch {
            await report(.failed(Self.describe(error)))
            return
        }
        guard !isStopped else { return }
        let syncEngine = initializedEngine()
        if transport.requiresFullPull {
            do {
                _ = try await pullFromICloud()
            } catch {
                await report(.failed(Self.describe(error)))
                return
            }
        }
        if transport.engineState == nil {
            syncEngine.state.add(pendingDatabaseChanges: [
                .saveZone(codec.recordZone)
            ])
        }
        await enqueueLocalChanges(on: syncEngine)
        // The engine fetches on a push, and one sent while Crest was closed
        // never arrives; it sends when a save is first queued, and saves
        // queued while a full pull held them back are not new. A start
        // fetches and sends once, as Sync Now does, and the status says how
        // that went.
        try? await exchange(on: syncEngine)
    }

    func stop() async {
        isStopped = true
        await engine?.cancelOperations()
        engine = nil
    }

    func notifyLocalChanges() async {
        guard !isStopped, !transport.awaitsAccountDecision else { return }
        let syncEngine = initializedEngine()
        await enqueueLocalChanges(on: syncEngine)
    }

    func syncNow() async throws {
        guard !isStopped else { throw CancellationError() }
        guard !transport.awaitsAccountDecision else {
            await report(.pausedForAccountConfirmation)
            return
        }
        try await exchange(on: initializedEngine())
    }

    /// Fetches what changed in iCloud, then sends what waits to upload,
    /// recovering with a full pull first when one is required. Reports
    /// syncing, then idle or the failure it throws.
    private func exchange(on syncEngine: CKSyncEngine) async throws {
        eventFailureDescription = nil
        await report(.syncing)
        do {
            if transport.requiresFullPull {
                _ = try await pullFromICloud()
            }
            try await syncEngine.fetchChanges(.init(scope: .zoneIDs([codec.recordZoneID])))
            try await settleArrivals()
            guard !isStopped else { throw CancellationError() }
            guard !transport.awaitsAccountDecision else {
                await report(.pausedForAccountConfirmation)
                return
            }
            // `fetchChanges` and `sendChanges` return normally even when the
            // events they drove failed, so reporting success from here would
            // paint "Up to date" over records that never landed.
            if let failure = eventFailureDescription {
                throw BrowserCloudSyncError.remoteChangeNotApplied(failure)
            }
            guard !transport.requiresFullPull else {
                throw BrowserCloudSyncError.remoteChangeNotApplied(
                    String(localized: "Pull from iCloud to recover an incomplete download."))
            }
            await enqueueLocalChanges(on: syncEngine)
            try await syncEngine.sendChanges(.init(scope: .zoneIDs([codec.recordZoneID])))
            guard !isStopped else { throw CancellationError() }
            if let failure = eventFailureDescription {
                throw BrowserCloudSyncError.remoteChangeNotApplied(failure)
            }
            await report(.idle)
        } catch {
            await report(.failed(Self.describe(error)))
            throw error
        }
    }

    /// Downloads every record in Crest's zone and merges it, then sends what
    /// waits to upload. Answers how many records the zone held.
    func pullFromICloud() async throws -> Int {
        guard !isStopped, !transport.awaitsAccountDecision, !isPullingSnapshot else {
            throw BrowserCloudSyncError.remoteChangeNotApplied(String(localized: "Sync is paused."))
        }
        isPullingSnapshot = true
        defer { isPullingSnapshot = false }
        await report(.syncing)
        do {
            // What waits is older than the snapshot, which recovers it if the
            // core refuses it now.
            try? await settleArrivals()
            let snapshot = try await BrowserCloudSnapshotLoader(database: database(), codec: codec).load()
            // An incomplete snapshot must never decide what this device holds;
            // the core refuses one whose payloads it cannot all read.
            guard snapshot.unreadable == 0 else {
                throw BrowserCloudSyncError.remoteChangeNotApplied(
                    String(
                        localized: "Some iCloud records could not be read. Update Crest on all devices and try again."))
            }
            let records = snapshot.records
            guard !isStopped, !transport.awaitsAccountDecision else {
                throw BrowserCloudSyncError.remoteChangeNotApplied(
                    String(localized: "The iCloud account changed during the download."))
            }
            try await mergeSnapshot(records)
            guard !transport.requiresFullPull else {
                throw BrowserCloudSyncError.remoteChangeNotApplied(
                    String(localized: "Some incoming changes still need to be recovered."))
            }
            eventFailureDescription = nil
            isPullingSnapshot = false
            let syncEngine = initializedEngine()
            await enqueueLocalChanges(on: syncEngine)
            await report(.fetched(records.count))
            // Nothing uploads while a pull runs or is required, and the saves
            // that waited are not offered again on their own.
            try await syncEngine.sendChanges(.init(scope: .zoneIDs([codec.recordZoneID])))
            if let failure = eventFailureDescription {
                throw BrowserCloudSyncError.remoteChangeNotApplied(failure)
            }
            await report(.idle)
            return records.count
        } catch {
            await report(.failed(Self.describe(error)))
            throw error
        }
    }

    /// Merges every record the zone holds. The core notes that a full pull must
    /// recover the merge before it is applied: state-update events may persist
    /// a newer cursor even when this merge fails or the app exits. It refuses a
    /// snapshot whole when it cannot read all of it.
    private func mergeSnapshot(_ records: [SyncRecord]) async throws {
        let merge = try await beginMerge()
        do {
            try await deliver(MergeCloudSnapshot(records: records))
            guard !isStopped, !transport.awaitsAccountDecision else {
                throw BrowserCloudSyncError.remoteChangeNotApplied(
                    String(localized: "Sync stopped while applying downloaded content."))
            }
        } catch {
            _ = try? await send(FinishCloudMerge(mergeID: merge, succeeded: false, fullSnapshot: true))
            throw error
        }
        try await send(FinishCloudMerge(mergeID: merge, succeeded: true, fullSnapshot: true))
    }

    /// Hands the core records that arrived with their server fields. It holds
    /// both, and any engine state saved after them, until it has the session
    /// take them together, so a long download does not rebuild the session for
    /// each small batch. Reports the ones it took, now or from earlier batches,
    /// and answers those it left out.
    @discardableResult
    private func takeArrivals(
        _ records: [SyncRecord], _ fields: CloudFieldChanges
    ) async throws -> [SyncRecordReference] {
        try await reportTaken(sendReceipts(TakeCloudArrivals(records: records, fields: Array(fields.updated.values))))
    }

    /// Has the core take whatever waits. Answers the records it left out.
    @discardableResult
    private func settleArrivals() async throws -> [SyncRecordReference] {
        try await reportTaken(sendReceipts(SettleCloudArrivals()))
    }

    private func reportTaken(_ receipts: CloudTransportReceipts) async -> [SyncRecordReference] {
        if let taken = receipts.taken, taken > 0, !transport.requiresFullPull { await report(.fetched(taken)) }
        if let skipped = receipts.skipped {
            // A newer build of Crest wrote some of these; the signal tells the
            // person why one device is missing something the others have.
            await report(
                .skippedRecords(
                    skipped.unreadable + skipped.fromNewerBuild, requiresAppUpdate: skipped.fromNewerBuild > 0))
        }
        return receipts.skipped?.records ?? []
    }

    func process(
        _ event: CKSyncEngine.Event,
        syncEngine: CKSyncEngine
    ) async {
        guard !isStopped else { return }
        do {
            switch event {
            case .stateUpdate(let event):
                try await send(SaveCloudEngineState(serialization: JSONEncoder().encode(event.stateSerialization)))
            case .accountChange(let event):
                if try await handleAccountChange(event) {
                    await report(.accountChanged)
                }
            case .fetchedRecordZoneChanges(let event):
                try await handleFetchedRecordZoneChanges(event, syncEngine: syncEngine)
            case .fetchedDatabaseChanges(let event):
                try await handleFetchedDatabaseChanges(event, syncEngine: syncEngine)
            case .sentRecordZoneChanges(let event):
                try await handleSentRecordZoneChanges(event, syncEngine: syncEngine)
            case .didFetchChanges:
                try await settleArrivals()
                await enqueueLocalChanges(on: syncEngine)
            case .willFetchChanges,
                .willFetchRecordZoneChanges,
                .didFetchRecordZoneChanges,
                .willSendChanges,
                .didSendChanges,
                .sentDatabaseChanges:
                break
            @unknown default:
                break
            }
        } catch {
            eventFailureDescription = Self.describe(error)
            await report(.failed(Self.describe(error)))
        }
    }

    func nextFetchChangesOptions(
        _ context: CKSyncEngine.FetchChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.FetchChangesOptions {
        var options = context.options
        options.scope = .zoneIDs(context.options.scope.contains(codec.recordZoneID) ? [codec.recordZoneID] : [])
        return options
    }

    func makeRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard !isStopped, !transport.awaitsAccountDecision,
            !transport.requiresFullPull, !isPullingSnapshot
        else { return nil }
        let changes = syncEngine.state.pendingRecordZoneChanges.filter {
            switch $0 {
            case .saveRecord(let id), .deleteRecord(let id):
                return id.zoneID == codec.recordZoneID && context.options.scope.contains($0)
            @unknown default:
                return false
            }
        }
        // Every stage the core queued settles first, so the batch carries the
        // newest records. A core that refuses to answer uploads nothing.
        await core.settleSync()
        // Records that wait were sent by the cloud after the copy this device
        // would upload over, so the session takes them first.
        guard (try? await settleArrivals()) != nil, !transport.requiresFullPull else { return nil }
        let source = BrowserCloudUploadSource(
            core: core, codec: codec,
            saves: changes.compactMap {
                guard case .saveRecord(let id) = $0 else { return nil }
                return id
            })
        do { try await source.prepare() } catch { return nil }
        guard !isStopped, !transport.awaitsAccountDecision,
            !transport.requiresFullPull, !isPullingSnapshot
        else { return nil }
        // The server fields each save uploads over, as the core keeps them. A
        // core that refuses to answer uploads nothing.
        let saves = changes.compactMap { change -> CKRecord.ID? in
            guard case .saveRecord(let id) = change else { return nil }
            return id
        }
        guard let kept = try? core.query(CloudFieldsOf(recordNames: saves.map(\.recordName))) else { return nil }
        let systemFields = Dictionary(kept.records.map { ($0.recordName, $0) }, uniquingKeysWith: { _, last in last })
        // The sendable closure takes a copy of the codec in the batch, never a
        // local named like the property: Swift 6.2 reads a same-named local
        // declared later in the scope as the one the filter above captures,
        // and refuses it.
        let batch = BrowserCloudUploadBatch(codec: codec, systemFields: systemFields, syncEngine: syncEngine)
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            await source.upload(for: recordID).record(for: recordID, in: batch)
        }
    }

    private func initializedEngine() -> CKSyncEngine {
        if let engine { return engine }
        let configuration = CKSyncEngine.Configuration(
            database: database(),
            // A saved state this build cannot read fetches everything again.
            stateSerialization: transport.engineState.flatMap {
                try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0)
            },
            delegate: self
        )
        let result = CKSyncEngine(configuration)
        engine = result
        return result
    }

    private func enqueueLocalChanges(on syncEngine: CKSyncEngine) async {
        // A core that refuses to answer queues nothing; the next journal change
        // asks again.
        guard let pending = try? await pendingUploads() else { return }
        guard !isStopped, !transport.awaitsAccountDecision else { return }
        syncEngine.state.add(pendingRecordZoneChanges: pending.map { .saveRecord(codec.recordID(for: $0)) })
    }

    /// The records the core's journal holds waiting to upload, once every
    /// stage the core queued has settled.
    private func pendingUploads() async throws -> [SyncRecordReference] {
        await core.settleSync()
        return try core.query(PendingUploads()).records
    }

    /// Sends the core an intent from the cloud on a utility thread: the core
    /// computes it on the thread that sends it, never the main thread, and what
    /// it changed reaches the main thread through its wake.
    @discardableResult
    private func deliver(_ intent: some CloudSyncIntent) async throws -> [Change] {
        let core = core
        return try await Task.detached(priority: .utility) { try core.deliver(intent) }.value
    }

    /// Sends the core an intent about the transport's own state on a utility
    /// thread, and keeps the state it answered.
    @discardableResult
    private func send(_ intent: some CloudTransportIntent) async throws -> CloudTransportState {
        _ = try await sendReceipts(intent)
        return transport
    }

    /// Sends the core an intent about the transport's own state, keeps the
    /// state it answered, and answers what else it told.
    private func sendReceipts(_ intent: some CloudTransportIntent) async throws -> CloudTransportReceipts {
        let core = core
        let receipts = CloudTransportReceipts(
            try await Task.detached(priority: .utility) { try core.transport(intent) }.value)
        if let state = receipts.transport { transport = state }
        return receipts
    }

    /// Asks the core to note a merge before it is applied, and answers the
    /// merge's name.
    private func beginMerge() async throws -> Int64 {
        guard let merge = try await sendReceipts(BeginCloudMerge()).mergeID else {
            preconditionFailure("The core began a merge without naming it.")
        }
        return merge
    }

    /// Keeps the server fields `changes` collected, in the core's device store.
    private func record(_ changes: inout CloudFieldChanges) async throws {
        guard !changes.isEmpty else { return }
        try await send(RecordCloudFields(updated: Array(changes.updated.values), removed: Array(changes.removed)))
        changes = CloudFieldChanges()
    }

    /// What the person is told of a failure: a refusal in the core's own words,
    /// anything else as it describes itself.
    private static func describe(_ error: any Error) -> String {
        (error as? Rejection)?.explanation ?? error.localizedDescription
    }

    private func handleFetchedRecordZoneChanges(
        _ event: CKSyncEngine.Event.FetchedRecordZoneChanges,
        syncEngine: CKSyncEngine
    ) async throws {
        guard !transport.awaitsAccountDecision else { return }
        // Each record is read on its own, so one this build cannot read never
        // costs the batch it arrived in: the change token advances whether or
        // not the records were applied, so a batch abandoned that way would
        // never be offered again.
        var records: [SyncRecord] = []
        var unreadable = 0
        var fields = CloudFieldChanges()
        for modification in event.modifications {
            guard modification.record.recordID.zoneID == codec.recordZoneID else { continue }
            fields.update(with: modification.record)
            if let record = codec.syncRecord(from: modification.record) {
                records.append(record)
            } else {
                unreadable += 1
            }
        }
        if !fields.isEmpty { try await takeArrivals(records, fields) }
        if unreadable > 0 { await report(.skippedRecords(unreadable, requiresAppUpdate: false)) }

        // A record somebody deleted from iCloud is saved again; a later batch
        // drops the save of one the journal no longer holds.
        var forgotten = CloudFieldChanges()
        for deletion in event.deletions where deletion.recordID.zoneID == codec.recordZoneID {
            forgotten.remove(recordName: deletion.recordID.recordName)
            if codec.reference(for: deletion.recordID) != nil {
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(deletion.recordID)])
            }
        }
        try await record(&forgotten)
    }

    private func handleFetchedDatabaseChanges(
        _ event: CKSyncEngine.Event.FetchedDatabaseChanges,
        syncEngine: CKSyncEngine
    ) async throws {
        guard !transport.awaitsAccountDecision else { return }
        guard
            let deletion = event.deletions.first(where: {
                $0.zoneID == codec.recordZoneID
            })
        else { return }
        let loss = Self.loss(afterZoneDeletion: deletion.reason)
        try await settleArrivals()
        try await send(ForgetCloudZone(loss: loss))
        if loss.restoresLocalRecords {
            syncEngine.state.add(pendingDatabaseChanges: [
                .saveZone(codec.recordZone)
            ])
            await enqueueLocalChanges(on: syncEngine)
        } else {
            // Somebody removed Crest's data from iCloud on purpose. Recreating
            // the zone and re-uploading every local record would undo that
            // before they finished reading the confirmation sheet. Local Spaces
            // stay untouched; the next deliberate start decides what to upload.
            await report(.cloudDataRemoved)
        }
    }

    /// Why a zone stopped existing, as the core decides whether to rebuild it
    /// from local records. A reason this build cannot name reads as a
    /// deletion, which Crest does not overrule.
    static func loss(afterZoneDeletion reason: CKDatabase.DatabaseChange.Deletion.Reason) -> CloudZoneLoss {
        switch reason {
        case .encryptedDataReset: .encryptedDataReset
        case .purged: .purged
        case .deleted: .deleted
        @unknown default: .deleted
        }
    }

    private func handleSentRecordZoneChanges(
        _ event: CKSyncEngine.Event.SentRecordZoneChanges,
        syncEngine: CKSyncEngine
    ) async throws {
        var uploaded: [UploadedRecord] = []
        var fields = CloudFieldChanges()
        for record in event.savedRecords where record.recordID.zoneID == codec.recordZoneID {
            fields.update(with: record)
            if let saved = codec.uploadedRecord(record) { uploaded.append(saved) }
        }
        if !uploaded.isEmpty {
            try await deliver(AcknowledgeUploads(records: uploaded))
            if !transport.requiresFullPull {
                await report(.uploaded(uploaded.count))
            }
        }

        // The newer copies the server holds are taken together, since each merge
        // rebuilds the session.
        var newer: [SyncRecord] = []
        var newerFields = CloudFieldChanges()
        var yielding: [CKRecord.ID] = []
        for failure in event.failedRecordSaves {
            let recordID = failure.record.recordID
            guard recordID.zoneID == codec.recordZoneID else { continue }
            switch failure.error.code {
            case .serverRecordChanged:
                if let serverRecord = failure.error.serverRecord {
                    if transport.overwritesCloud {
                        fields.update(with: serverRecord)
                        syncEngine.state.add(
                            pendingRecordZoneChanges: [.saveRecord(recordID)]
                        )
                        continue
                    }
                    newerFields.update(with: serverRecord)
                    if let record = codec.syncRecord(from: serverRecord) {
                        newer.append(record)
                    } else {
                        yielding.append(recordID)
                    }
                }
            case .zoneNotFound:
                fields.remove(recordName: recordID.recordName)
                syncEngine.state.add(pendingDatabaseChanges: [
                    .saveZone(codec.recordZone)
                ])
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            case .unknownItem:
                fields.remove(recordName: recordID.recordName)
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            case .networkFailure,
                .networkUnavailable,
                .zoneBusy,
                .serviceUnavailable,
                .notAuthenticated,
                .operationCancelled:
                break
            default:
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            }
        }
        try await record(&fields)
        if !newerFields.isEmpty {
            // CloudKit requires the server copy's change tag as the retry base.
            // The journal deterministically reconciles the semantic values, then
            // the refreshed system fields let the next save target that server
            // version.
            if !yielding.isEmpty { await report(.skippedRecords(yielding.count, requiresAppUpdate: false)) }
            let leftOut = try await takeArrivals(newer, newerFields) + settleArrivals()
            yielding += leftOut.map(codec.recordID(for:))
            // A server copy this build cannot read, usually of a newer schema,
            // cannot be applied here. Leaving the local save pending would retry
            // the same conflict forever and poison every atomic batch it rides
            // in, so it yields until the app can read it.
            await enqueueLocalChanges(on: syncEngine)
            syncEngine.state.remove(pendingRecordZoneChanges: yielding.map { .saveRecord($0) })
        }
        // The overwrite ends once everything this device staged uploaded.
        if transport.overwritesCloud { try await send(SettleCloudOverwrite()) }
    }

    /// Whether the account change pauses sync until the person decides which
    /// copy to keep, as the core decides.
    private func handleAccountChange(
        _ event: CKSyncEngine.Event.AccountChange
    ) async throws -> Bool {
        let transition: CloudAccountTransition =
            switch event.changeType {
            case .switchAccounts: .switchAccounts
            case .signOut: .signOut
            case .signIn: .signIn
            @unknown default: .unknown
            }
        return try await send(ObserveCloudAccountChange(transition: transition)).awaitsAccountDecision
    }
}

/// The server fields a CloudKit event changed, collected to keep in one
/// intent: each record's newest, and the records whose fields went.
struct CloudFieldChanges {
    // MARK: - Variables

    private(set) var updated: [String: CloudRecordFields] = [:]
    private(set) var removed: Set<String> = []

    var isEmpty: Bool { updated.isEmpty && removed.isEmpty }

    // MARK: - Actions - Changes

    mutating func update(with record: CKRecord) {
        let fields = CloudRecordFields(record: record)
        removed.remove(fields.recordName)
        updated[fields.recordName] = fields
    }

    mutating func remove(recordName: String) {
        updated.removeValue(forKey: recordName)
        removed.insert(recordName)
    }
}
