import Foundation
import XCTest

@testable import Crest

@MainActor
final class BrowserCredentialTests: XCTestCase {
    func testCredentialOriginKeepsSchemeAndNondefaultPortInsideTheBoundary() throws {
        let secure = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com/login")))
        )
        let insecure = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "http://example.com/login")))
        )
        let alternatePort = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com:8443/login")))
        )
        let ipv6 = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://[::1]:8443/login")))
        )

        XCTAssertNotEqual(secure, insecure)
        XCTAssertNotEqual(secure, alternatePort)
        XCTAssertEqual(alternatePort.description, "https://example.com:8443")
        XCTAssertEqual(ipv6.description, "https://[::1]:8443")
        XCTAssertTrue(secure.isSecure)
        XCTAssertFalse(insecure.isSecure)
        XCTAssertNil(CredentialOrigin(url: try XCTUnwrap(URL(string: "ftp://example.com/file"))))
    }

    func testCredentialOriginRejectsPercentEscapedHostsInsteadOfDecodingThemTwice() throws {
        XCTAssertNil(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://a%40b.com/login"))))
        XCTAssertNil(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://a%2Fb.com/login"))))
        XCTAssertNil(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://[fe80::1%25en0]/login"))))
        XCTAssertNil(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://%3A%3A1/login"))))
        // A host an authentication challenge or a stored password names is not
        // parsed into another one.
        XCTAssertNil(CredentialOrigin(securityProtocol: "https", host: "a@b.com", port: 443))
        XCTAssertNil(CredentialOrigin(securityProtocol: "https", host: "a/b.com", port: 443))
        XCTAssertNil(CredentialOrigin(securityProtocol: "https", host: "b.com#a", port: 443))
        XCTAssertNil(CredentialOrigin(securityProtocol: "https", host: "fe80::1%en0", port: 443))
        XCTAssertEqual(
            CredentialOrigin(securityProtocol: "https", host: "2001:db8::1", port: 8443)?.host, "2001:db8::1")
    }

    func testLegacyCredentialDescriptorDecodesAsAWebFormCredential() throws {
        let spaceID = UUID()
        let origin = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com")))
        )
        let descriptor = CredentialDescriptor(
            spaceID: spaceID,
            origin: origin,
            username: "legacy",
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let encoded = try JSONEncoder().encode(descriptor)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "scope")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(CredentialDescriptor.self, from: legacyData)

        XCTAssertEqual(decoded.scope, .webForm)
    }

    func testDisabledSpaceDoesNotOfferOrSaveCrestCredentials() async throws {
        var seed = SessionState.Seed.preview
        let space = try XCTUnwrap(seed.spaces.first)
        seed.spaces[0].settings.credentialPreferences = CredentialPreferences(
            isEnabled: false, syncsCrestPasswordsWithICloud: true, alsoOffersSaveToSystemPasswords: false,
            neverSavedSites: [])
        let vault = InMemoryCredentialVault()
        let store = BrowserStore(
            seed: seed,
            credentialVault: vault
        )
        let origin = try XCTUnwrap(
            CredentialOrigin(
                url: try XCTUnwrap(
                    URL(string: "https://accounts.crest.test/login")
                )
            )
        )
        let stored = makeCredential(
            spaceID: space.id,
            origin: origin,
            username: "saved-user",
            password: "saved-secret"
        )
        try await vault.save(stored, in: space.id)

        let suggestions = try await store.passwords.credentialSuggestions(
            for: try XCTUnwrap(URL(string: origin.description)),
            in: space.id
        )
        XCTAssertTrue(suggestions.isEmpty)

        let protectionSpace = BrowserHTTPAuthenticationProtectionSpace(
            origin: origin,
            credentialScope: .httpBasic(realm: "Members")
        )
        let reusedHTTPAuthentication =
            try await store.passwords
            .httpAuthenticationCredential(
                for: protectionSpace,
                in: space.id
            )
        XCTAssertNil(
            reusedHTTPAuthentication
        )

        let candidate = BrowserCredentialSaveCandidate(
            id: UUID(),
            origin: origin,
            topLevelOrigin: origin,
            username: "new-user",
            password: "new-secret",
            passwordKind: .current,
            isCrossOriginFrame: false,
            submittedAt: .now
        )
        do {
            _ = try await store.passwords.credentialSavePlan(
                for: candidate,
                in: space.id
            )
            XCTFail("A disabled manager must reject a stale save prompt")
        } catch {
            XCTAssertEqual(
                error as? CredentialVaultError,
                .refused(.managerOff)
            )
        }
    }

    func testASignInPromptLoginChangesOnlyWithItsPassword() async throws {
        let seed = SessionState.Seed.preview
        let space = try XCTUnwrap(seed.spaces.first)
        let store = BrowserStore(seed: seed, credentialVault: InMemoryCredentialVault())
        let protectionSpace = BrowserHTTPAuthenticationProtectionSpace(
            origin: try XCTUnwrap(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://accounts.crest.test")))),
            credentialScope: .httpBasic(realm: "Members"))
        let dates = [1_000, 2_000, 3_000].map { Date(timeIntervalSince1970: $0) }
        let saved = try await store.passwords.saveHTTPAuthenticationCredential(
            username: "member", password: "secret", protectionSpace: protectionSpace, in: space.id, now: dates[0])

        let reused = try await store.passwords.saveHTTPAuthenticationCredential(
            username: "member", password: "secret", protectionSpace: protectionSpace, in: space.id,
            replacing: saved, now: dates[1])
        XCTAssertEqual(reused.updatedAt, dates[0])
        XCTAssertNil(reused.passwordChangedAt)
        XCTAssertEqual(reused.lastUsedAt, dates[1])

        let changed = try await store.passwords.saveHTTPAuthenticationCredential(
            username: "member", password: "new-secret", protectionSpace: protectionSpace, in: space.id,
            replacing: reused, now: dates[2])
        XCTAssertEqual(changed.id, saved.id)
        XCTAssertEqual(changed.updatedAt, dates[2])
        XCTAssertEqual(changed.passwordChangedAt, dates[2])
    }

    func testKeychainVaultUsesAnExactServiceNamespaceBeforeLookup() async throws {
        let work = UUID()
        let personal = UUID()
        let origin = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com")))
        )
        let itemStore = RecordingCredentialKeychainStore()
        let vault = KeychainCredentialVault(store: itemStore, servicePrefix: "test.crest")
        let workCredential = makeCredential(
            spaceID: work,
            origin: origin,
            username: "person",
            password: "work-secret",
            isSynchronizable: true
        )
        let personalCredential = makeCredential(
            spaceID: personal,
            origin: origin,
            username: "person",
            password: "personal-secret"
        )

        try await vault.save(workCredential, in: work)
        try await vault.save(personalCredential, in: personal)
        _ = try await vault.descriptors(matching: origin, in: work)
        _ = try await vault.credential(id: workCredential.descriptor.id, in: personal)

        let workService = CredentialKeychainNamespace.service(for: work, prefix: "test.crest")
        let personalService = CredentialKeychainNamespace.service(for: personal, prefix: "test.crest")
        let requests = await itemStore.requests

        XCTAssertTrue(requests.contains(.upsert(service: workService)))
        XCTAssertTrue(requests.contains(.upsert(service: personalService)))
        XCTAssertTrue(requests.contains(.descriptorItems(service: workService)))
        XCTAssertFalse(
            requests.contains(.items(service: workService)),
            "Listing password metadata must not read every Keychain secret."
        )
        XCTAssertTrue(
            requests.contains(
                .item(
                    service: personalService,
                    account: workCredential.descriptor.id.uuidString.lowercased()
                )
            )
        )
        XCTAssertFalse(
            requests.contains { request in
                request.service == CredentialKeychainNamespace.productionPrefix
            })

        let storedWorkItemResult = await itemStore.storedItem(
            service: workService,
            account: workCredential.descriptor.id.uuidString.lowercased()
        )
        let storedWorkItem = try XCTUnwrap(storedWorkItemResult)
        XCTAssertTrue(storedWorkItem.isSynchronizable)
        XCTAssertEqual(String(data: storedWorkItem.secret, encoding: .utf8), "work-secret")
        XCTAssertFalse(
            String(data: storedWorkItem.metadata, encoding: .utf8)?.contains("work-secret") == true
        )
    }

    func testKeychainVaultMigratesSynchronizationWithoutChangingTheSecretOrNamespace() async throws {
        let spaceID = UUID()
        let origin = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com")))
        )
        let itemStore = RecordingCredentialKeychainStore()
        let vault = KeychainCredentialVault(store: itemStore, servicePrefix: "test.crest")
        let credential = makeCredential(
            spaceID: spaceID,
            origin: origin,
            username: "person",
            password: "unchanged-secret"
        )

        try await vault.save(credential, in: spaceID)
        try await vault.setSynchronizable(true, in: spaceID)

        let service = CredentialKeychainNamespace.service(for: spaceID, prefix: "test.crest")
        let storedItemResult = await itemStore.storedItem(
            service: service,
            account: credential.descriptor.id.uuidString.lowercased()
        )
        let storedItem = try XCTUnwrap(storedItemResult)
        let storedDescriptor = try JSONDecoder().decode(
            CredentialDescriptor.self,
            from: storedItem.metadata
        )
        XCTAssertTrue(storedItem.isSynchronizable)
        XCTAssertTrue(storedDescriptor.isSynchronizable)
        XCTAssertEqual(String(data: storedItem.secret, encoding: .utf8), "unchanged-secret")
    }

    func testKeychainVaultFailsClosedForCrossSpaceMetadata() async throws {
        let work = UUID()
        let personal = UUID()
        let origin = try XCTUnwrap(
            CredentialOrigin(url: try XCTUnwrap(URL(string: "https://example.com")))
        )
        let itemStore = RecordingCredentialKeychainStore()
        let vault = KeychainCredentialVault(store: itemStore, servicePrefix: "test.crest")
        let hostileDescriptor = makeCredential(
            spaceID: personal,
            origin: origin,
            username: "intruder",
            password: "secret"
        ).descriptor
        let hostileItem = CredentialKeychainItem(
            account: hostileDescriptor.id.uuidString.lowercased(),
            metadata: try JSONEncoder().encode(hostileDescriptor),
            secret: Data("secret".utf8),
            isSynchronizable: false
        )
        await itemStore.upsert(
            hostileItem,
            in: CredentialKeychainNamespace.service(for: work, prefix: "test.crest")
        )

        let offered = try await vault.descriptors(matching: origin, in: work)
        XCTAssertTrue(offered.isEmpty, "Cross-Space metadata must never be offered")
        let unreadableCount = try await vault.unreadableCredentialCount(in: work)
        XCTAssertEqual(unreadableCount, 1)
        do {
            _ = try await vault.credential(id: hostileDescriptor.id, in: work)
            XCTFail("Expected malformed cross-Space metadata to fail closed")
        } catch {
            XCTAssertEqual(error as? CredentialVaultError, .malformedStoredCredential)
        }
    }

    func testPasswordsScopeSuggestionsAndSecretLookupToTheirSpace() async throws {
        let vault = InMemoryCredentialVault()
        let store = BrowserStore(
            seed: .preview,
            credentialVault: vault
        )
        let spaces = store.spaceModels
        let work = try XCTUnwrap(spaces.first)
        let personal = try XCTUnwrap(spaces.dropFirst().first)
        let url = try XCTUnwrap(URL(string: "https://accounts.example.com/sign-in"))

        let workDescriptor = try await store.passwords.saveCredential(
            username: "same-user",
            password: "work-secret",
            for: url,
            in: work.id
        )

        let personalDescriptor = try await store.passwords.saveCredential(
            username: "same-user",
            password: "personal-secret",
            for: url,
            in: personal.id
        )
        let personalSuggestions = try await store.passwords.credentialSuggestions(for: url, in: personal.id)
        let personalInventory = try await store.passwords.savedCredentialDescriptors(in: personal.id)
        let personalSecret = try await store.passwords.credential(id: personalDescriptor.id, in: personal.id)
        let workSecretFromPersonal = try await store.passwords.credential(id: workDescriptor.id, in: personal.id)
        XCTAssertEqual(personalSuggestions, [personalDescriptor])
        XCTAssertEqual(personalInventory, [personalDescriptor])
        XCTAssertEqual(personalSecret?.password, "personal-secret")
        XCTAssertNil(workSecretFromPersonal)

        let workSuggestions = try await store.passwords.credentialSuggestions(for: url, in: work.id)
        let workInventory = try await store.passwords.savedCredentialDescriptors(in: work.id)
        let workSecret = try await store.passwords.credential(id: workDescriptor.id, in: work.id)
        let personalSecretFromWork = try await store.passwords.credential(id: personalDescriptor.id, in: work.id)
        XCTAssertEqual(workSuggestions, [workDescriptor])
        XCTAssertEqual(workInventory, [workDescriptor])
        XCTAssertEqual(workSecret?.password, "work-secret")
        XCTAssertNil(personalSecretFromWork)
    }

    func testPasswordsAreNotSuggestedOrSavedOnHTTP() async throws {
        let store = BrowserStore(
            seed: .preview,
            credentialVault: InMemoryCredentialVault()
        )
        let insecureURL = try XCTUnwrap(URL(string: "http://example.com/login"))

        let spaceID = store.selectedSpaceID
        let insecureSuggestions = try await store.passwords.credentialSuggestions(for: insecureURL, in: spaceID)
        XCTAssertEqual(insecureSuggestions, [])
        do {
            _ = try await store.passwords.saveCredential(
                username: "person",
                password: "secret",
                for: insecureURL,
                in: spaceID
            )
            XCTFail("Expected insecure password storage to be rejected")
        } catch {
            XCTAssertEqual(error as? CredentialVaultError, .refused(.insecureOrigin))
        }
    }

    func testSensitiveCredentialRevealAuthenticatesBeforeReadingTheExactSpace() async throws {
        let vault = InMemoryCredentialVault()
        let store = BrowserStore(
            seed: .preview,
            credentialVault: vault
        )
        let work = try XCTUnwrap(store.spaceModels.first)
        let personal = try XCTUnwrap(store.spaceModels.dropFirst().first)
        let descriptor = try await store.passwords.saveCredential(
            username: "person@example.com",
            password: "work-secret",
            for: try XCTUnwrap(URL(string: "https://accounts.crest.test/login")),
            in: work.id
        )
        let deniedAuthenticator = StubBrowserCredentialAuthenticator(allowsAccess: false)
        let deniedAccess = BrowserCredentialSensitiveAccess(
            browser: store,
            authenticator: deniedAuthenticator
        )

        do {
            _ = try await deniedAccess.revealCredential(id: descriptor.id, in: work.id)
            XCTFail("A denied local authentication must not reveal a password")
        } catch {
            XCTAssertEqual(
                error as? BrowserCredentialSensitiveAccessError,
                .authenticationDenied
            )
        }
        XCTAssertEqual(deniedAuthenticator.reasons.count, 1)

        let allowedAuthenticator = StubBrowserCredentialAuthenticator(allowsAccess: true)
        let allowedAccess = BrowserCredentialSensitiveAccess(
            browser: store,
            authenticator: allowedAuthenticator
        )
        let exact = try await allowedAccess.revealCredential(
            id: descriptor.id,
            in: work.id
        )
        XCTAssertEqual(exact.password, "work-secret")

        do {
            _ = try await allowedAccess.revealCredential(
                id: descriptor.id,
                in: personal.id
            )
            XCTFail("Authentication must not weaken exact-Space lookup")
        } catch {
            XCTAssertEqual(
                error as? BrowserCredentialSensitiveAccessError,
                .missingCredential
            )
        }
    }

    func testAuthenticatedCredentialExportContainsOnlyOneSpace() async throws {
        let vault = InMemoryCredentialVault()
        let store = BrowserStore(
            seed: .preview,
            credentialVault: vault
        )
        let work = try XCTUnwrap(store.spaceModels.first)
        let personal = try XCTUnwrap(store.spaceModels.dropFirst().first)
        _ = try await store.passwords.saveCredential(
            username: "work,person@example.com",
            password: "line one\n\"line two\"",
            for: try XCTUnwrap(URL(string: "https://accounts.crest.test/login")),
            in: work.id,
            displayName: "Crest, Account"
        )
        _ = try await store.passwords.saveCredential(
            username: "personal@example.com",
            password: "personal-secret-must-not-export",
            for: try XCTUnwrap(URL(string: "https://accounts.crest.test/login")),
            in: personal.id
        )
        let authenticator = StubBrowserCredentialAuthenticator(allowsAccess: true)
        let access = BrowserCredentialSensitiveAccess(
            browser: store,
            authenticator: authenticator
        )

        let exported = try await access.exportCredentials(in: work.id)
        let csv = try XCTUnwrap(String(data: exported.contents, encoding: .utf8))

        XCTAssertTrue(csv.contains("\"work,person@example.com\""))
        XCTAssertFalse(csv.contains("personal-secret-must-not-export"))
        XCTAssertEqual(authenticator.reasons.count, 1)
    }

    /// A group keeps its passwords in its primary: one saved in a Sub-Space
    /// is kept there and fills in every Space of the group. Deleting the
    /// primary hands them to the Sub-Space that takes the group over, each
    /// with its notes and code, even when the deletion stops after it began
    /// and resumes later, and when an earlier build copied a login without
    /// them before it stopped. Resuming never gives back notes and a code
    /// cleared from a copy since.
    func testAGroupKeepsItsPasswordsInItsPrimaryAndHandsThemToItsSuccessor() async throws {
        let vaults: [any CredentialVault] = [
            InMemoryCredentialVault(),
            KeychainCredentialVault(store: InMemoryCredentialKeychainStore(), servicePrefix: "test.crest"),
        ]
        for vault in vaults {
            let kind = "\(type(of: vault))"
            var seed = SessionState.Seed.preview
            let primary = seed.spaces[0]
            seed.spaces[1].membership = SpaceMembership(
                primaryID: primary.id, sharedProfileID: primary.ownProfileID,
                modifiedAt: Date(timeIntervalSince1970: 1_000)
            )
            let subSpace = seed.spaces[1]
            let store = BrowserStore(seed: seed, credentialVault: vault)
            let url = try XCTUnwrap(URL(string: "https://accounts.crest.test/login"))

            let saved = try await store.passwords.saveCredential(
                username: "member", password: "secret", for: url, in: subSpace.id)
            XCTAssertEqual(saved.spaceID, primary.id, kind)
            let suggested = try await store.passwords.credentialSuggestions(for: url, in: subSpace.id)
            XCTAssertEqual(suggested.map(\.id), [saved.id], kind)
            let earlier = try await store.passwords.saveCredential(
                username: "earlier", password: "secret", for: url, in: primary.id)
            let extras = BrowserCredentialExtras(
                notes: "In the safe.", codeLink: "otpauth://totp/Example?secret=JBSWY3DPEHPK3PXP")
            for login in [saved, earlier] {
                try await vault.saveExtras(extras, for: login, in: primary.id)
            }
            // An earlier build copied `earlier` alone before it stopped.
            let earlierLogin = try await vault.credential(id: earlier.id, in: primary.id)
            try await vault.save(try XCTUnwrap(earlierLogin).moved(to: subSpace.id), in: subSpace.id)

            let interrupted = GroupDeletionDeleter(core: store.core, failures: 1)
            do {
                try await store.deleteSpace(primary.id, newPrimaryID: subSpace.id, dataDeleter: interrupted)
                XCTFail("The first attempt stops before it erases anything: \(kind)")
            } catch {}
            let copiedExtras = try await vault.extras(id: saved.id, in: subSpace.id)
            XCTAssertEqual(copiedExtras, extras, kind)
            let copy = try await vault.credential(id: saved.id, in: subSpace.id)
            try await vault.saveExtras(.empty, for: try XCTUnwrap(copy).descriptor, in: subSpace.id)
            await store.resumePendingSpaceDeletions(dataDeleter: interrupted)

            let handedOver = try await vault.inventory(in: subSpace.id)
            XCTAssertEqual(handedOver.descriptors.map(\.id), [earlier.id, saved.id], kind)
            XCTAssertEqual(handedOver.extras[earlier.id], extras.summary, kind)
            let earlierExtras = try await vault.extras(id: earlier.id, in: subSpace.id)
            XCTAssertEqual(earlierExtras, extras, kind)
            let savedExtras = try await vault.extras(id: saved.id, in: subSpace.id)
            XCTAssertNil(savedExtras, kind)
            let left = try await vault.inventory(in: primary.id)
            XCTAssertTrue(left.descriptors.isEmpty, kind)
            let leftExtras = try await vault.extras(id: saved.id, in: primary.id)
            XCTAssertNil(leftExtras, kind)
            XCTAssertNil(store.spaceModel(primary.id), kind)
        }
    }

    /// A page fills the logins its popup offers: in a Sub-Space, those its
    /// group's primary keeps, and one saved for another website that the
    /// person added this site to. A login kept outside the page's group, or
    /// saved for another site alone, never fills, and each says why.
    func testAPageFillsWhatItsSpaceGroupOffersAndNothingElse() async throws {
        let seed = SessionState.Seed.subSpaces
        let (work, clientA, personal) = (seed.spaces[0], seed.spaces[1], seed.spaces[3])
        let store = BrowserStore(seed: seed, credentialVault: InMemoryCredentialVault())
        let url = try XCTUnwrap(URL(string: "https://accounts.crest.test/login"))
        let origin = try XCTUnwrap(CredentialOrigin(url: url))
        let saved = try await store.passwords.saveCredential(
            username: "member", password: "secret", for: url, in: clientA.id)
        XCTAssertEqual(saved.spaceID, work.id)

        let page = BrowserCredentialPageState<Int>(spaceID: clientA.id, core: store.core)
        let fields: [[String: Any]] = [
            [
                "index": 0, "type": "text", "autocomplete": "username", "name": "user", "id": "", "label": "",
                "placeholder": "", "visible": true, "hasValue": false, "entered": false,
            ],
            [
                "index": 1, "type": "password", "autocomplete": "current-password", "name": "pass", "id": "",
                "label": "", "placeholder": "", "visible": true, "hasValue": false, "entered": false,
            ],
        ]
        let focus: [String: Any] = [
            "version": 2, "event": "focus", "trusted": true, "formID": "form-1", "readingID": 1, "fields": fields,
            "focusedField": 0, "values": [String: String](),
        ]
        page.receive(
            try XCTUnwrap(BrowserCredentialFormMessage(body: focus)), frameOrigin: origin, topLevelOrigin: origin,
            isMainFrame: true, fillTarget: 1)
        let request = try XCTUnwrap(page.fillRequest)

        let member = try await store.passwords.credentialToFill(id: saved.id, in: clientA.id)
        XCTAssertNoThrow(try page.fillContext(for: request.id, credential: member))
        let other = try XCTUnwrap(CredentialOrigin(url: try XCTUnwrap(URL(string: "https://sso.crest.test"))))
        let added = makeCredential(
            spaceID: work.id, origin: other, username: "added", password: "secret", sites: [origin])
        XCTAssertNoThrow(try page.fillContext(for: request.id, credential: added))
        let elsewhere = makeCredential(spaceID: work.id, origin: other, username: "elsewhere", password: "secret")
        XCTAssertThrowsError(try page.fillContext(for: request.id, credential: elsewhere)) {
            XCTAssertEqual($0 as? BrowserCredentialFillError, .otherSite)
        }
        let outside = makeCredential(spaceID: personal.id, origin: origin, username: "personal", password: "secret")
        XCTAssertThrowsError(try page.fillContext(for: request.id, credential: outside)) {
            XCTAssertEqual($0 as? BrowserCredentialFillError, .otherSpace)
        }
    }

    private func makeCredential(
        spaceID: UUID,
        origin: CredentialOrigin,
        username: String,
        password: String,
        isSynchronizable: Bool = false,
        sites: [CredentialOrigin] = []
    ) -> BrowserCredential {
        BrowserCredential(
            descriptor: CredentialDescriptor(
                spaceID: spaceID,
                origin: origin,
                username: username,
                createdAt: Date(timeIntervalSince1970: 1_000),
                isSynchronizable: isSynchronizable,
                sites: sites
            ),
            password: password
        )
    }
}

/// Erases what a deletion names, after stopping the first `failures` times.
@MainActor
private final class GroupDeletionDeleter: BrowserSpaceDataDeleting {
    private let core: CrestCore
    private var failures: Int

    init(core: CrestCore, failures: Int) {
        self.core = core
        self.failures = failures
    }

    func deleteData(for deletion: SpaceDeletionState) async throws {
        guard failures == 0 else {
            failures -= 1
            throw BrowserSpaceDeletionError.dataNotErased
        }
        try await core.eraseProfiles(of: deletion)
    }
}

@MainActor
private final class StubBrowserCredentialAuthenticator: BrowserDeviceAuthenticating {
    let allowsAccess: Bool
    private(set) var reasons: [String] = []

    init(allowsAccess: Bool) {
        self.allowsAccess = allowsAccess
    }

    func authenticate(reason: String) async throws -> Bool {
        reasons.append(reason)
        return allowsAccess
    }
}

private actor RecordingCredentialKeychainStore: CredentialKeychainStoring {
    enum Request: Equatable, Sendable {
        case descriptorItems(service: String)
        case items(service: String)
        case item(service: String, account: String)
        case upsert(service: String)
        case delete(service: String, account: String)
        case deleteAll(service: String)

        var service: String {
            switch self {
            case .descriptorItems(let service), .items(let service),
                .upsert(let service), .deleteAll(let service):
                service
            case .item(let service, _), .delete(let service, _):
                service
            }
        }
    }

    private var storage: [String: [String: CredentialKeychainItem]] = [:]
    private(set) var requests: [Request] = []

    func descriptorItems(in service: String) -> [CredentialKeychainDescriptorItem] {
        requests.append(.descriptorItems(service: service))
        return storage[service, default: [:]].values.map {
            CredentialKeychainDescriptorItem(
                account: $0.account,
                metadata: $0.metadata,
                isSynchronizable: $0.isSynchronizable
            )
        }
    }

    func items(in service: String) -> [CredentialKeychainItem] {
        requests.append(.items(service: service))
        return Array(storage[service, default: [:]].values)
    }

    func item(account: String, in service: String) -> CredentialKeychainItem? {
        requests.append(.item(service: service, account: account))
        return storage[service]?[account]
    }

    func upsert(_ item: CredentialKeychainItem, in service: String) {
        requests.append(.upsert(service: service))
        storage[service, default: [:]][item.account] = item
    }

    func delete(account: String, in service: String) {
        requests.append(.delete(service: service, account: account))
        storage[service]?[account] = nil
    }

    func deleteAll(in service: String) {
        requests.append(.deleteAll(service: service))
        storage[service] = nil
    }

    func storedItem(service: String, account: String) -> CredentialKeychainItem? {
        storage[service]?[account]
    }
}
