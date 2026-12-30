#if SLICCY
    import CloudKit
    import Foundation

    /// The private database of the app's CloudKit container.
    @MainActor
    final class SliccyCloudKitTabDatabase: SliccySharedTabDatabase {
        // MARK: - Variables

        private let database: CKDatabase

        // MARK: - Initializers

        init(containerIdentifier: String) {
            database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
        }

        // MARK: - Actions - Records

        func changes(since token: Data?) async throws -> SliccySharedTabChanges {
            let since = token.flatMap {
                try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
            }
            let page = try await database.recordZoneChanges(inZoneWith: SliccySharedTabCodec.zoneID, since: since)
            var records: [CKRecord] = []
            for result in page.modificationResultsByID.values {
                records.append(try result.get().record)
            }
            return SliccySharedTabChanges(
                records: records, deletions: page.deletions.map(\.recordID),
                token: try? NSKeyedArchiver.archivedData(withRootObject: page.changeToken, requiringSecureCoding: true),
                moreComing: page.moreComing)
        }

        func save(_ record: CKRecord) async throws {
            do {
                try await modify(saving: record)
            } catch let error as CKError where error.code == .zoneNotFound {
                _ = try await database.modifyRecordZones(
                    saving: [CKRecordZone(zoneID: SliccySharedTabCodec.zoneID)], deleting: [])
                try await modify(saving: record)
            }
        }

        func delete(_ recordID: CKRecord.ID) async throws {
            do {
                let (_, deleted) = try await database.modifyRecords(saving: [], deleting: [recordID])
                try deleted[recordID]?.get()
            } catch let error as CKError where [.unknownItem, .zoneNotFound].contains(error.code) {
                return
            }
        }

        private func modify(saving record: CKRecord) async throws {
            let (saved, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
            _ = try saved[record.recordID]?.get()
        }
    }
#endif
