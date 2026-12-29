#if SLICCY
    import CryptoKit
    import Foundation
    import Security
    import Synchronization

    /// The file one profile's session cookies are saved in, sealed with a key
    /// of the profile's own in the device-only Keychain and bound to its
    /// store, so one profile's can't stand in for another's. Reads and writes
    /// take turns on a queue of the file's own.
    final class SliccySessionCookieFile: Sendable {
        // MARK: - Types

        enum Contents: Sendable {
            case cookies([SliccySavedCookie])
            /// The device hasn't been unlocked since it started, so the key
            /// can't be read yet.
            case locked
            /// There is no file, or there was one nothing can open, which is
            /// deleted.
            case nothing
        }

        private enum KeyFailure: Error {
            case missing
            case locked
            case keychain(OSStatus)
        }

        // MARK: - Static Variables

        static let service = ProductContainer.deviceKeychainItem("ai.sliccy.session-cookies")

        // MARK: - Variables

        let storeID: UUID
        private let url: URL
        private let keychain: any SecurityCredentialKeychainClient
        private let queue: DispatchQueue
        /// The cookies the next write saves, which a later save replaces while
        /// the queue is busy.
        private let unwritten = Mutex<[SliccySavedCookie]?>(nil)

        var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

        // MARK: - Initializers

        init(storeID: UUID, directory: URL, keychain: any SecurityCredentialKeychainClient) {
            self.storeID = storeID
            self.keychain = keychain
            url = directory.appendingPathComponent(storeID.uuidString)
            queue = DispatchQueue(label: "ai.sliccy.session-cookies.\(storeID.uuidString)", qos: .userInitiated)
        }

        // MARK: - Actions - Reading

        func read() async -> Contents {
            await withCheckedContinuation { continuation in
                queue.async { continuation.resume(returning: self.contents()) }
            }
        }

        private func contents() -> Contents {
            guard exists else { return .nothing }
            do {
                // The key comes first: the device lets the file be read from
                // the same unlock on.
                let key = try key()
                let box = try AES.GCM.SealedBox(combined: try Data(contentsOf: url))
                let plain = try AES.GCM.open(box, using: key, authenticating: context)
                return .cookies(try JSONDecoder().decode([SliccySavedCookie].self, from: plain))
            } catch KeyFailure.locked {
                return .locked
            } catch {
                deleteFile()
                log("couldn't be read and are deleted", error)
                return .nothing
            }
        }

        // MARK: - Actions - Writing

        /// Replaces the file with `cookies`, or deletes it when there are none
        /// or it can't be written, which `failed` then hears.
        func replace(with cookies: [SliccySavedCookie], failed: @escaping @Sendable () -> Void) {
            unwritten.withLock { $0 = cookies }
            queue.async {
                guard let cookies = self.unwritten.withLock({ $0.take() }) else { return }
                do {
                    guard !cookies.isEmpty else { return self.deleteFile() }
                    try self.write(cookies)
                } catch {
                    self.deleteFile()
                    self.log("couldn't be saved", error)
                    failed()
                }
            }
        }

        private func write(_ cookies: [SliccySavedCookie]) throws {
            let sealed = try AES.GCM.seal(
                try JSONEncoder().encode(cookies), using: try keyMakingOne(), authenticating: context)
            guard let combined = sealed.combined else { throw CocoaError(.fileWriteUnknown) }
            var directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // A folder left out of backups leaves out what is in it, from the
            // moment a file is made there.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            try combined.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }

        /// Returns once everything asked for so far is done.
        func settle() {
            queue.sync {}
        }

        /// Settles without holding up the caller's thread.
        func settled() async {
            await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
        }

        // MARK: - Actions - Deleting

        /// Deletes the file, and what still waited to be written to it, before
        /// it returns.
        func delete() {
            unwritten.withLock { $0 = nil }
            queue.sync { deleteFile() }
        }

        /// Deletes the file and the key it was sealed with.
        func deleteWithKey() {
            delete()
            _ = keychain.delete(keyQuery)
        }

        private func deleteFile() {
            do { try FileManager.default.removeItem(at: url) } catch CocoaError.fileNoSuchFile {} catch {
                log("couldn't be deleted", error)
            }
        }

        // MARK: - Actions - Key

        private var context: Data { Data("sliccy-session-cookies/1\0\(storeID.uuidString)".utf8) }

        private var keyQuery: [CFString: Any] {
            [
                kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrAccount: storeID.uuidString,
                kSecUseDataProtectionKeychain: true,
            ]
        }

        private func key() throws(KeyFailure) -> SymmetricKey {
            var query = keyQuery
            query[kSecReturnData] = true
            let found = keychain.copyMatching(query)
            switch found.status {
            case errSecSuccess:
                guard let data = found.result as? Data else { throw .keychain(errSecDecode) }
                return SymmetricKey(data: data)
            case errSecItemNotFound: throw .missing
            case errSecInteractionNotAllowed: throw .locked
            default: throw .keychain(found.status)
            }
        }

        private func keyMakingOne() throws(KeyFailure) -> SymmetricKey {
            do { return try key() } catch .missing {
                let key = SymmetricKey(size: .bits256)
                var item = keyQuery
                item[kSecValueData] = key.withUnsafeBytes { Data($0) }
                item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                item[kSecAttrSynchronizable] = false
                let added = keychain.add(item)
                guard added == errSecSuccess else { throw .keychain(added) }
                return key
            }
        }

        // MARK: - Actions - Log

        /// Names the step and the kind of error alone: what a decoder or the
        /// file system says could name what the file holds.
        private func log(_ step: String, _ error: any Error) {
            let reason =
                switch error {
                case KeyFailure.missing: "the key is gone"
                case KeyFailure.locked: "the key is locked"
                case KeyFailure.keychain(let status): "Keychain \(status)"
                default: "\((error as NSError).domain) \((error as NSError).code)"
                }
            DiagnosticLog.sessionCookies.error("Saved session cookies \(step): \(reason)")
        }
    }
#endif
