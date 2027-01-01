#if SLICCY_INTUNE
    import CryptoKit
    import Foundation

    /// Whose the Work Space on this device is, noted beside the record the core
    /// keeps of it, so it stays out of backups, can be read when the Space's
    /// folder can't, and goes with the wipe. It is only ever compared with an
    /// account that signed in, so it holds a digest of the account's object ID
    /// under a random salt, never the ID, a name, an address or a tenant.
    struct SliccyWorkSpaceOwner {
        // MARK: - Types

        private struct Note: Codable {
            let salt: UUID
            let digest: Data

            init(_ accountID: String, salt: UUID = UUID()) {
                self.salt = salt
                digest = Data(SHA256.hash(data: Data((salt.uuidString + accountID.lowercased()).utf8)))
            }
        }

        // MARK: - Variables

        private let file: URL
        private var note: Note? {
            (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Note.self, from: $0) }
        }

        // MARK: - Initializers

        init(record: URL) {
            file = record.appendingPathComponent("account.json")
        }

        // MARK: - Actions - Accounts

        /// Whether the Space was made for an account other than `accountID`.
        /// One with no note, as when the app ended just after making it, counts
        /// as this account's.
        func isAnother(than accountID: String) -> Bool {
            note.map { Note(accountID, salt: $0.salt).digest != $0.digest } ?? false
        }

        /// Notes that the Space is `accountID`'s, unless that is noted.
        func note(_ accountID: String) {
            if let note, Note(accountID, salt: note.salt).digest == note.digest { return }
            try? JSONEncoder().encode(Note(accountID)).write(
                to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
#endif
