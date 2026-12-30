#if SLICCY
    import CloudKit
    import Foundation

    // MARK: - Types

    /// One page of the zone's changes, with the token to fetch the next from.
    struct SliccySharedTabChanges {
        var records: [CKRecord]
        var deletions: [CKRecord.ID]
        var token: Data?
        var moreComing: Bool
    }

    /// What tab sharing reads and writes in iCloud: the `SliccyTabs` zone's
    /// changes, and saving or deleting one record. CloudKit in the app; memory
    /// in tests.
    @MainActor
    protocol SliccySharedTabDatabase: AnyObject {
        /// The changes after `token`, or every record for nil. Throws for a
        /// page any of whose records failed, so its token is never committed
        /// past a record that wasn't read.
        func changes(since token: Data?) async throws -> SliccySharedTabChanges
        /// Saves `record` over the server's copy, which only this device
        /// writes, making the zone first when it isn't there.
        func save(_ record: CKRecord) async throws
        /// Deletes the record `recordID` names; one already gone counts as
        /// deleted.
        func delete(_ recordID: CKRecord.ID) async throws
    }
#endif
