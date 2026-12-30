import Foundation
import XCTest

@testable import Crest

/// A session the core keeps in its library in a temporary directory, opened
/// the way a launch opens it, and read back the way the next launch would.
@MainActor
final class BrowserStoredSessionHarness {
    // MARK: - Variables

    let directory: URL
    let favicons: InMemoryBrowserFaviconStore
    let core: CrestCore
    let store: BrowserStore
    private var library: BrowserStoredLibrary { BrowserStoredLibrary(directory: directory) }

    // MARK: - Initializers

    /// Gives a new file the session a core opens from `seed`, or without one
    /// the session a first launch starts with, as its first session, with the
    /// journal of a device that has staged nothing yet, `syncDeviceID` when
    /// named, then opens it with a window on its launch Space. The images
    /// `favicons` holds are the ones its tabs wear.
    convenience init(
        seed: SessionState.Seed?, syncDeviceID: UUID? = nil,
        favicons: InMemoryBrowserFaviconStore = InMemoryBrowserFaviconStore()
    ) throws {
        try self.init(
            seed: seed, journalData: syncDeviceID.map { StoredSyncJournal.fresh(deviceID: $0) }, favicons: favicons)
    }

    /// Gives a new file the session a core opens from `seed` and the journal
    /// `journalData` holds, which only the core reads, as its first session,
    /// then opens it as above.
    init(
        seed: SessionState.Seed?, journalData: Data?,
        favicons: InMemoryBrowserFaviconStore = InMemoryBrowserFaviconStore()
    ) throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        self.favicons = favicons
        core = try CrestCore(configuration: AppConfiguration(storageDirectory: directory.path))
        try BrowserInstalledRelease.adopt(seed, journalData: journalData, into: core)
        store = try Self.open(core, favicons: favicons)
    }

    /// A file of device `syncDeviceID` whose first session is the one a core
    /// opens from `seed`, opened as above, once its launch staged it: its
    /// journal holds every record of the session, none of them uploaded yet.
    static func staged(
        seed: SessionState.Seed, syncDeviceID: UUID = UUID(),
        favicons: InMemoryBrowserFaviconStore = InMemoryBrowserFaviconStore()
    ) async throws -> BrowserStoredSessionHarness {
        let harness = try BrowserStoredSessionHarness(seed: seed, syncDeviceID: syncDeviceID, favicons: favicons)
        await harness.core.settleSync()
        return harness
    }

    /// A file of device `syncDeviceID` whose first session is the one a core
    /// opens from `seed`, opened as above, once the cloud saved everything
    /// its launch staged: a device that has already uploaded the session.
    static func uploaded(
        seed: SessionState.Seed, syncDeviceID: UUID = UUID(),
        favicons: InMemoryBrowserFaviconStore = InMemoryBrowserFaviconStore()
    ) async throws -> BrowserStoredSessionHarness {
        let harness = try BrowserStoredSessionHarness(seed: seed, syncDeviceID: syncDeviceID, favicons: favicons)
        _ = try await harness.uploadPendingRecords()
        return harness
    }

    /// Opens the file a harness left behind, as a launch after a crash would.
    private init(copying directory: URL, favicons: InMemoryBrowserFaviconStore) throws {
        self.directory = directory
        self.favicons = favicons
        core = try CrestCore(configuration: AppConfiguration(storageDirectory: directory.path))
        store = try Self.open(core, favicons: favicons)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func open(_ core: CrestCore, favicons: InMemoryBrowserFaviconStore) throws -> BrowserStore {
        let stored = try BrowserCoreSessionAuthority.openStored(in: core, favicons: favicons)
        return BrowserStore.production(
            stored: stored, core: core, favicons: favicons, credentialVault: InMemoryCredentialVault())
    }

    // MARK: - Actions - Launches

    /// The file as the process would leave it if it stopped now, opened by a
    /// new launch. This harness keeps its own core and file.
    func relaunch() async throws -> BrowserStoredSessionHarness {
        await store.flushPendingSyncPersistence()
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try library.copy(to: copy)
        return try BrowserStoredSessionHarness(copying: copy, favicons: favicons)
    }

    // MARK: - Actions - Reading the file

    /// The session the file holds now, as the next launch opens it, and its
    /// journal. The session is read from a copy of the file, so this harness
    /// keeps its own. The read model keeps no disposable seed's marker, so,
    /// like `BrowserStore.sessionSeed`, the session carries none.
    func stored() throws -> (session: SessionState.Seed, journal: StoredSyncJournal?) {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: copy) }
        try library.copy(to: copy)
        let reader = try CrestCore(configuration: AppConfiguration(storageDirectory: copy.path))
        var session: SessionState?
        for case .workspaceOpened(let opened) in try reader.send(OpenWorkspace(kind: .persistent, seed: nil)) {
            session = opened.session
        }
        var seed = try XCTUnwrap(session).seed
        seed.disposableSeedMarker = nil
        let journal = try library.journal().map(StoredSyncJournal.init)
        return (seed, journal)
    }

    /// The sync journal's bytes, as an installed release would keep it.
    func storedJournalData() throws -> Data? {
        try library.journal()
    }

    /// The sync journal the file holds: every record the core accepted, since
    /// the core saves each change of one before it accepts it. The cloud's word
    /// that it saved uploads is there once the core flushed it.
    func storedJournal() throws -> StoredSyncJournal {
        try Self.storedJournal(in: directory)
    }

    /// The sync journal the library in `directory` holds.
    static func storedJournal(in directory: URL) throws -> StoredSyncJournal {
        try StoredSyncJournal(try XCTUnwrap(try BrowserStoredLibrary(directory: directory).journal()))
    }

    // MARK: - Actions - Cloud sync

    /// Sends `intent` to the core as the cloud transport does, from another
    /// thread, and returns once the drain that brought what it changed and
    /// the notice of its delivery have run on the main queue.
    func deliver(_ intent: some CloudSyncIntent) async throws {
        let core = core
        try await Task.detached { _ = try core.deliver(intent) }.value
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    }

    /// Sends `intent` to the core on the main thread, which a test may do,
    /// and applies what it changed at once.
    func deliverNow(_ intent: some CloudSyncIntent) throws {
        try core.deliver(intent)
        core.drain()
    }

    /// Every record that waits to upload once the stages queued so far
    /// settled, as the transport uploads them.
    func pendingRecords() async throws -> [SyncRecord] {
        await core.settleSync()
        return try core.query(RecordsToUpload(records: try core.query(PendingUploads()).records)).records
    }

    /// Uploads every record that waits to upload, as `pendingRecords()` reads
    /// them, and acknowledges them as the transport does once the cloud saved
    /// them. Answers what the cloud now holds of them.
    func uploadPendingRecords() async throws -> [SyncRecord] {
        let records = try await pendingRecords()
        try deliverNow(
            AcknowledgeUploads(
                records: records.map {
                    UploadedRecord(record: SyncRecordReference(kind: $0.kind, id: $0.id), version: $0.version)
                }))
        return records
    }

    /// Every record the journal holds that the transport would send, once the
    /// stages queued so far settled.
    func heldRecords() async throws -> [SyncRecord] {
        await core.settleSync()
        return try core.query(RecordsToUpload(records: try storedJournal().records.map(\.reference))).records
    }

    /// A second device that took everything this device's journal holds from
    /// the cloud onto a fresh install, as a device joining the same iCloud
    /// does.
    func joiningDevice() async throws -> BrowserStoredSessionHarness {
        let other = try BrowserStoredSessionHarness(seed: nil)
        try other.deliverNow(ReplaceSeedWithCloudRecords(records: try await heldRecords()))
        return other
    }

    /// Acknowledges every record waiting to upload, at the version the journal
    /// holds it at, as the transport does once the cloud saved them.
    func acknowledgePendingUploads() throws {
        let pending = try core.query(PendingUploads()).records
        let records = try core.query(RecordsToUpload(records: pending)).records
        try deliverNow(
            AcknowledgeUploads(
                records: records.map {
                    UploadedRecord(record: SyncRecordReference(kind: $0.kind, id: $0.id), version: $0.version)
                }))
    }

    /// Whether the journal the file holds is the one the core last told the
    /// app about: as many records, as many of them waiting to upload.
    func storedJournalIsPublished() throws -> Bool {
        let stored = try storedJournal()
        return core.state.syncJournal?.records == stored.records.count
            && core.state.syncJournal?.pendingRecords == stored.pending.count
    }

    /// The Space the device table the file holds records `window` showing,
    /// or nil when it keeps no record of that window.
    func storedShownSpace(of window: UUID) throws -> UUID? {
        try library.shownSpace(of: window)
    }
}
