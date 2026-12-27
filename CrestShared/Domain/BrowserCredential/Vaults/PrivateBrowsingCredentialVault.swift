import Foundation

actor PrivateBrowsingCredentialVault: CredentialVault {
    func descriptors(in spaceID: UUID) async throws -> [CredentialDescriptor] {
        []
    }

    func descriptors(
        matching origin: CredentialOrigin,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor] {
        []
    }

    func descriptors(
        matching protectionSpace: BrowserHTTPAuthenticationProtectionSpace,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor] {
        []
    }

    func unreadableCredentialCount(in spaceID: UUID) async throws -> Int {
        0
    }

    func credential(
        id: UUID,
        in spaceID: UUID
    ) async throws -> BrowserCredential? {
        nil
    }

    func credentials(in spaceID: UUID) async throws -> [BrowserCredential] {
        []
    }

    func save(_ credential: BrowserCredential, in spaceID: UUID) async throws {
        throw CredentialVaultError.refused(.privateBrowsing)
    }

    func replaceAll(_ credentials: [BrowserCredential], in spaceID: UUID) async throws {
        throw CredentialVaultError.refused(.privateBrowsing)
    }

    func setSynchronizable(_ isSynchronizable: Bool, in spaceID: UUID) async throws {
        throw CredentialVaultError.refused(.privateBrowsing)
    }

    func delete(id: UUID, in spaceID: UUID) async throws {}

    func deleteAll(in spaceID: UUID) async throws {}

    func deleteUnreadableCredentials(in spaceID: UUID) async throws {}

    func extras(id: UUID, in spaceID: UUID) async throws -> BrowserCredentialExtras? {
        nil
    }

    func extras(in spaceID: UUID) async throws -> [UUID: BrowserCredentialExtras] {
        [:]
    }

    func saveExtras(_ extras: BrowserCredentialExtras, for descriptor: CredentialDescriptor, in spaceID: UUID)
        async throws
    {
        throw CredentialVaultError.refused(.privateBrowsing)
    }
}
