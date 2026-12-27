import Foundation

// MARK: - Types

/// A Space's saved passwords as settings lists them, how many more no longer
/// read back, and what each login keeps beside its password.
struct CredentialInventory: Sendable {
    let descriptors: [CredentialDescriptor]
    let unreadableCount: Int
    var extras: [UUID: BrowserCredentialExtrasSummary] = [:]
}

protocol CredentialVault: Sendable {
    func descriptors(in spaceID: UUID) async throws -> [CredentialDescriptor]
    func descriptors(
        matching origin: CredentialOrigin,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor]
    func descriptors(
        matching protectionSpace: BrowserHTTPAuthenticationProtectionSpace,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor]
    /// How many of the Space's items no longer read back. The listings above
    /// leave them out, so the rest of the Space stays usable.
    func unreadableCredentialCount(in spaceID: UUID) async throws -> Int
    /// The Space's readable descriptors and its unreadable count together, as
    /// `descriptors(in:)` and `unreadableCredentialCount(in:)` answer them.
    func inventory(in spaceID: UUID) async throws -> CredentialInventory

    func credential(id: UUID, in spaceID: UUID) async throws -> BrowserCredential?
    /// Every login the Space keeps that reads back, with its password, in no
    /// order.
    func credentials(in spaceID: UUID) async throws -> [BrowserCredential]
    func save(_ credential: BrowserCredential, in spaceID: UUID) async throws
    /// Replaces one Space's complete credential inventory as one logical mutation.
    /// Implementations restore the prior inventory if any replacement write fails.
    func replaceAll(_ credentials: [BrowserCredential], in spaceID: UUID) async throws
    func setSynchronizable(_ isSynchronizable: Bool, in spaceID: UUID) async throws
    func delete(id: UUID, in spaceID: UUID) async throws
    func deleteAll(in spaceID: UUID) async throws
    /// Removes the items `unreadableCredentialCount(in:)` counts.
    func deleteUnreadableCredentials(in spaceID: UUID) async throws

    /// The notes and code the login `id` keeps beside its password, or nil
    /// when it keeps none.
    func extras(id: UUID, in spaceID: UUID) async throws -> BrowserCredentialExtras?
    /// What each of the Space's logins keeps beside its password, by the
    /// login's identity, leaving out what no longer reads back.
    func extras(in spaceID: UUID) async throws -> [UUID: BrowserCredentialExtras]
    /// Keeps `extras` beside the password of the login `descriptor`
    /// describes, which must be saved; empty extras remove what it kept.
    func saveExtras(_ extras: BrowserCredentialExtras, for descriptor: CredentialDescriptor, in spaceID: UUID)
        async throws
}

extension CredentialVault {
    // MARK: - Actions - Reading

    func inventory(in spaceID: UUID) async throws -> CredentialInventory {
        CredentialInventory(
            descriptors: try await descriptors(in: spaceID),
            unreadableCount: try await unreadableCredentialCount(in: spaceID))
    }

    // MARK: - Actions - Moving

    /// Moves every credential the Space `source` keeps into the Space
    /// `destination`'s, each with its identity, notes and code. Each is
    /// written there before it leaves here, so a stop partway leaves a copy,
    /// never a loss. Moving again after an interruption keeps a copy already
    /// made as it is now, edits included, but gives one that has no notes or
    /// code the ones its original keeps, as for a login an earlier build
    /// copied without them. A moved login is gone from `source`, so nothing
    /// cleared or deleted from its copy since comes back.
    func moveAll(from source: UUID, to destination: UUID) async throws {
        let copied = Set(try await descriptors(in: destination).map(\.id))
        for descriptor in try await descriptors(in: source) {
            guard let credential = try await credential(id: descriptor.id, in: source) else { continue }
            let copy = credential.moved(to: destination)
            if !copied.contains(descriptor.id) {
                try await save(copy, in: destination)
            }
            if let extras = try await extras(id: descriptor.id, in: source),
                try await self.extras(id: descriptor.id, in: destination) == nil
            {
                try await saveExtras(extras, for: copy.descriptor, in: destination)
            }
            try await delete(id: descriptor.id, in: source)
        }
    }
}
