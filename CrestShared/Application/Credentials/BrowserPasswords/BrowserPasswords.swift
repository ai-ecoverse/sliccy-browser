import Foundation

// MARK: - Types

struct BrowserCredentialSaveResult: Equatable, Sendable {
    let descriptor: CredentialDescriptor
    let disposition: BrowserCredentialSaveDisposition
}

struct BrowserCredentialSaveOperation {
    let id: UUID
    let completion: Task<Void, Never>
}

/// The passwords, one-time codes, addresses and payment cards a window's
/// workspace saves and fills. Each password belongs to a Space, and the core
/// says which Spaces' vaults a Space reads and whether it may fill or save.
@MainActor
final class BrowserPasswords {
    // MARK: - Static Variables

    /// The saved logins a move is carrying between Spaces now, from any
    /// window: a login moves once at a time, so opposing moves can't each
    /// delete the copy the other wrote.
    static var loginsBeingMoved: Set<UUID> = []

    // MARK: - Variables

    /// Where each Space's passwords live.
    let credentialVault: any CredentialVault
    /// Where the addresses and payment cards live: supplied by the credential
    /// vault itself so storage stays polymorphic.
    let autofillVault: BrowserAutofillVault
    let core: CrestCore
    /// The saves under way, so a second save of one login waits for the first.
    var saveOperations: [BrowserCredentialSaveKey: BrowserCredentialSaveOperation] = [:]
    let isPrivateBrowsing: Bool
    private let family: BrowserStoreFamily

    // MARK: - Initializers

    init(credentialVault: any CredentialVault, family: BrowserStoreFamily, isPrivateBrowsing: Bool, core: CrestCore) {
        self.credentialVault = credentialVault
        autofillVault = (credentialVault as? any BrowserAutofillVaultProviding)?.makeAutofillVault() ?? .inMemory
        self.family = family
        self.isPrivateBrowsing = isPrivateBrowsing
        self.core = core
    }

    // MARK: - Actions - Spaces

    func requireSpace(_ spaceID: UUID) throws -> SpaceModel {
        guard let space = core.state.workspaces[family.workspaceID]?.spaces.model(spaceID) else {
            throw CredentialVaultError.missingSpace
        }
        return space
    }

    /// Whether the passwords of `spaceID` serve `use`, for a page of `origin`
    /// when one is named, and the Spaces whose vaults hold them, as the core
    /// answers. Throws `missingSpace` for a Space the core does not know.
    func credentialAccess(
        _ use: CredentialUse, in spaceID: UUID, origin: CredentialOrigin? = nil
    ) throws(CredentialVaultError) -> CredentialAccessAnswer {
        do {
            return try core.query(
                CredentialAccess(workspaceID: family.workspaceID, spaceID: spaceID, use: use, origin: origin))
        } catch {
            throw .missingSpace
        }
    }

    /// The Spaces whose passwords the group of `spaceID` reads, the one that
    /// keeps its new passwords first: the group's primary, then the Sub-Spaces,
    /// which keep what they saved before they joined, as the core answers.
    func credentialSpaceIDs(of spaceID: UUID) -> [UUID] {
        (try? credentialAccess(.read, in: spaceID).vaults) ?? [spaceID]
    }

    /// What `read` answers for each vault of the group of `spaceID`, the
    /// primary's first.
    func groupDescriptors(
        of spaceID: UUID, _ read: (UUID) async throws -> [CredentialDescriptor]
    ) async throws -> [CredentialDescriptor] {
        var descriptors: [CredentialDescriptor] = []
        for vault in credentialSpaceIDs(of: spaceID) { descriptors += try await read(vault) }
        return descriptors
    }

    /// The vault of the group of `spaceID` that keeps `existing`, or the one
    /// that keeps the group's new passwords. Throws when `existing` belongs to
    /// another group.
    func credentialVaultID(of spaceID: UUID, keeping existing: CredentialDescriptor?) throws -> UUID {
        let vaults = credentialSpaceIDs(of: spaceID)
        guard let existing else { return vaults[0] }
        guard vaults.contains(existing.spaceID) else {
            throw CredentialVaultError.spaceMismatch(expected: vaults[0], actual: existing.spaceID)
        }
        return existing.spaceID
    }

    // MARK: - Actions - Reading

    func credentialSuggestions(
        for origin: CredentialOrigin,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor] {
        guard let url = URL(string: origin.description) else {
            throw CredentialVaultError.invalidOrigin
        }
        return try await credentialSuggestions(for: url, in: spaceID)
    }

    /// The passwords the Space's group keeps: the ones its primary keeps for
    /// the group and the ones each Sub-Space saved before it joined.
    func savedCredentialDescriptors(in spaceID: UUID) async throws -> [CredentialDescriptor] {
        _ = try requireSpace(spaceID)
        return try await groupDescriptors(of: spaceID) { try await credentialVault.descriptors(in: $0) }
    }

    /// The passwords the Space's group keeps, with how many more no longer
    /// read back, which every list and suggestion leaves out: one read of
    /// each vault.
    func savedCredentialInventory(in spaceID: UUID) async throws -> CredentialInventory {
        _ = try requireSpace(spaceID)
        var descriptors: [CredentialDescriptor] = []
        var unreadableCount = 0
        var extras: [UUID: BrowserCredentialExtrasSummary] = [:]
        for vault in credentialSpaceIDs(of: spaceID) {
            let inventory = try await credentialVault.inventory(in: vault)
            descriptors += inventory.descriptors
            unreadableCount += inventory.unreadableCount
            extras.merge(inventory.extras) { kept, _ in kept }
        }
        return CredentialInventory(descriptors: descriptors, unreadableCount: unreadableCount, extras: extras)
    }

    /// The notes and code the login `id` keeps, from whichever vault of the
    /// Space's group keeps it, or nil when it keeps none.
    func credentialExtras(id: UUID, in spaceID: UUID) async throws -> BrowserCredentialExtras? {
        _ = try requireSpace(spaceID)
        for vault in credentialSpaceIDs(of: spaceID) {
            if let extras = try await credentialVault.extras(id: id, in: vault) { return extras }
        }
        return nil
    }

    /// The notes and code of every login the Space's group keeps, by login:
    /// one read of each vault.
    func credentialExtras(in spaceID: UUID) async throws -> [UUID: BrowserCredentialExtras] {
        _ = try requireSpace(spaceID)
        var extras: [UUID: BrowserCredentialExtras] = [:]
        for vault in credentialSpaceIDs(of: spaceID) {
            extras.merge(try await credentialVault.extras(in: vault)) { kept, _ in kept }
        }
        return extras
    }

    func credentialSuggestions(
        for url: URL,
        in spaceID: UUID
    ) async throws -> [CredentialDescriptor] {
        _ = try requireSpace(spaceID)
        let origin = CredentialOrigin(url: url)
        guard try credentialAccess(.fill, in: spaceID, origin: origin).refusal == nil else { return [] }
        guard let origin else {
            throw CredentialVaultError.invalidOrigin
        }
        return try await groupDescriptors(of: spaceID) {
            try await credentialVault.descriptors(matching: origin, in: $0)
        }
    }

    /// The password `id` names among the ones the Space's group keeps.
    func credential(id: UUID, in spaceID: UUID) async throws -> BrowserCredential? {
        _ = try requireSpace(spaceID)
        for vault in credentialSpaceIDs(of: spaceID) {
            if let credential = try await credentialVault.credential(id: id, in: vault) { return credential }
        }
        return nil
    }

    /// Every login the Space's group keeps that reads back, with its
    /// password: one read of each vault.
    func savedCredentials(in spaceID: UUID) async throws -> [BrowserCredential] {
        _ = try requireSpace(spaceID)
        var credentials: [BrowserCredential] = []
        for vault in credentialSpaceIDs(of: spaceID) {
            credentials += try await credentialVault.credentials(in: vault)
        }
        return credentials
    }

    /// The login `id` names, for a fill in a page of `spaceID`, or why it
    /// can't be had: deleted since the popup listed it, or unreadable.
    func credentialToFill(id: UUID, in spaceID: UUID) async throws(BrowserCredentialFillError) -> BrowserCredential {
        let credential: BrowserCredential?
        do {
            credential = try await self.credential(id: id, in: spaceID)
        } catch {
            throw .unreadable
        }
        guard let credential else { throw .unavailable }
        return credential
    }

    func credentialInventory(in spaceID: UUID) async throws -> [BrowserCredential] {
        _ = try requireSpace(spaceID)
        let descriptors = try await credentialVault.descriptors(in: spaceID)
        var credentials: [BrowserCredential] = []
        credentials.reserveCapacity(descriptors.count)
        for descriptor in descriptors {
            guard
                let credential = try await credentialVault.credential(
                    id: descriptor.id,
                    in: spaceID
                ),
                credential.descriptor == descriptor,
                credential.descriptor.spaceID == spaceID
            else {
                throw BrowserCredentialSensitiveAccessError.malformedCredentialInventory
            }
            credentials.append(credential)
        }
        return credentials
    }

    func httpAuthenticationCredential(
        for protectionSpace: BrowserHTTPAuthenticationProtectionSpace,
        in spaceID: UUID
    ) async throws -> BrowserCredential? {
        _ = try requireSpace(spaceID)
        guard try credentialAccess(.fill, in: spaceID, origin: protectionSpace.origin).refusal == nil else {
            return nil
        }
        let descriptors = try await groupDescriptors(of: spaceID) {
            try await credentialVault.descriptors(matching: protectionSpace, in: $0)
        }
        // Without a recency answer from the core, nothing is filled.
        guard let descriptor = try? core.mostRecentCredential(descriptors) else {
            return nil
        }
        return try await credentialVault.credential(id: descriptor.id, in: descriptor.spaceID)
    }

    // MARK: - Actions - Generated passwords and system Passwords

    /// How to compose a generated password in `style` that meets
    /// `requirements`, the limits of the field it is for. The password itself
    /// is drawn natively, so it never enters the core.
    func strongPasswordRecipe(
        for requirements: PasswordRequirements = .none, style: PasswordStyle = .grouped
    ) throws -> StrongPasswordRecipe {
        do {
            return try core.query(StrongPassword(requirements: requirements, style: style))
        } catch {
            throw BrowserStrongPasswordGenerationError.unavailable
        }
    }

    /// Whether this launch can offer saved passwords to the system's Passwords
    /// app. A core that refuses the platform's facts reports it unsupported.
    var systemPasswordWriteThroughAvailability: SystemPasswordWriteThroughAvailability {
        (try? core.query(BrowserSystemPasswordWriteThroughSystem.facts()))?.availability ?? .unsupportedPlatform
    }

    /// Whether a save prompt in a Space with these preferences goes on to
    /// offer the password to the system's Passwords app. A core that cannot
    /// answer does not offer it.
    func offersSystemPasswordWriteThrough(for preferences: CredentialPreferences) -> Bool {
        let offer = SystemPasswordOffer(
            spaceOffersSystemPasswords: preferences.alsoOffersSaveToSystemPasswords,
            availability: systemPasswordWriteThroughAvailability, isPrivateBrowsing: isPrivateBrowsing)
        return (try? core.query(offer))?.offers ?? false
    }
}
