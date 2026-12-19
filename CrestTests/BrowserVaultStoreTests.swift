import Foundation
import Security
import XCTest

@testable import Crest

/// A vault's values must outlive Crest, stay within their Space and origin,
/// and never answer anyone but the vault. The key a vault seals with stays in
/// Crest: no call hands it out, and it goes with its Space.
@MainActor
final class BrowserVaultStoreTests: XCTestCase {
    /// Keeps items by the attributes a query names, as the Keychain matches
    /// them.
    private final class MemoryKeychain: SecurityCredentialKeychainClient, @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [[CFString: Any]] = []
        /// Holds up the next read until the test lets it go, which keeps a
        /// call running.
        private var held: (entered: DispatchSemaphore, proceed: DispatchSemaphore)?

        var items: [[CFString: Any]] { lock.withLock { stored } }

        /// Holds up the next read; `entered` signals once it is held.
        func holdNextRead() -> (entered: DispatchSemaphore, proceed: DispatchSemaphore) {
            let hold = (entered: DispatchSemaphore(value: 0), proceed: DispatchSemaphore(value: 0))
            lock.withLock { held = hold }
            return hold
        }

        private func matches(_ item: [CFString: Any], _ query: [CFString: Any]) -> Bool {
            [kSecAttrService, kSecAttrAccount, kSecAttrGeneric].allSatisfy { attribute in
                guard let wanted = query[attribute] else { return true }
                return (item[attribute] as? NSObject)?.isEqual(wanted) == true
            }
        }

        func copyMatching(_ query: [CFString: Any]) -> (status: OSStatus, result: CFTypeRef?) {
            if let hold = lock.withLock({ () -> (entered: DispatchSemaphore, proceed: DispatchSemaphore)? in
                defer { held = nil }
                return held
            }) {
                hold.entered.signal()
                hold.proceed.wait()
            }
            guard let item = items.first(where: { matches($0, query) }) else { return (errSecItemNotFound, nil) }
            return (errSecSuccess, item[kSecValueData] as CFTypeRef?)
        }

        func update(_: [CFString: Any], attributes _: [CFString: Any]) -> OSStatus { errSecSuccess }

        func add(_ attributes: [CFString: Any]) -> OSStatus {
            lock.withLock {
                guard !stored.contains(where: { matches($0, attributes) }) else { return errSecDuplicateItem }
                stored.append(attributes)
                return errSecSuccess
            }
        }

        func delete(_ query: [CFString: Any]) -> OSStatus {
            lock.withLock { stored.removeAll { matches($0, query) } }
            return errSecSuccess
        }

        /// Every vault key's bytes, without its id.
        var vaultKeys: [Data] {
            items.filter { $0[kSecAttrService] as? String == "com.pauldavis.crest.vault-key" }
                .compactMap { ($0[kSecValueData] as? Data)?.prefix(32) }
        }
    }

    /// Blocks the calling thread, which must not be the test's, until
    /// `semaphore` is signalled.
    private nonisolated static func wait(for semaphore: DispatchSemaphore) {
        semaphore.wait()
    }

    private var directory: URL!
    private let keychain = MemoryKeychain()
    private let vault = "https://vault.sliccy.ai"

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private var store: BrowserVaultStore { BrowserVaultStore(directory: directory, keychain: keychain) }

    private func bridge(_ profileID: UUID) -> BrowserVaultStoreBridge {
        BrowserVaultStoreBridge(profileID: profileID, store: store)
    }

    /// What `bridge` answers `body` posted from `origin`, or the refusal.
    private func post(
        _ body: [String: Any], to bridge: BrowserVaultStoreBridge, from origin: String? = nil
    ) async throws -> Result<(any Sendable)?, BrowserVaultRefusal> {
        let data = try JSONSerialization.data(withJSONObject: body)
        let call = try XCTUnwrap(BrowserVaultStoreBridge.call(in: data))
        return await bridge.enqueue(call, origin: origin ?? vault).value
    }

    private func text(_ result: Result<(any Sendable)?, BrowserVaultRefusal>) throws -> String {
        try XCTUnwrap(try result.get() as? String)
    }

    private func refusal(_ result: Result<(any Sendable)?, BrowserVaultRefusal>) -> BrowserVaultRefusal? {
        guard case .failure(let refusal) = result else { return nil }
        return refusal
    }

    private func files() throws -> [Data] {
        let paths = (try? FileManager.default.subpathsOfDirectory(atPath: directory.path)) ?? []
        return try paths.compactMap { name -> Data? in
            let url = directory.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            return isDirectory.boolValue ? nil : try Data(contentsOf: url)
        }
    }

    private func base64(_ text: String) -> String { Data(text.utf8).base64EncodedString() }

    func testAValueOutlivesTheStoreThatWroteIt() throws {
        let profile = UUID()
        try store.set("sealed", for: "records", profileID: profile, origin: vault)
        XCTAssertEqual(try store.value(for: "records", profileID: profile, origin: vault), "sealed")
        XCTAssertEqual(try store.keys(profileID: profile, origin: vault), ["records"])
        try store.remove("records", profileID: profile, origin: vault)
        XCTAssertNil(try store.value(for: "records", profileID: profile, origin: vault))
    }

    func testValuesStayWithinTheirSpaceAndOrigin() throws {
        let profile = UUID()
        try store.set("sealed", for: "records", profileID: profile, origin: vault)
        XCTAssertNil(try store.value(for: "records", profileID: UUID(), origin: vault))
        XCTAssertNil(try store.value(for: "records", profileID: profile, origin: "https://other.example"))
    }

    func testValuesOnDiskAreSealed() throws {
        let profile = UUID()
        try store.set("recognisable-value", for: "records", profileID: profile, origin: vault)
        let contents = try files()
        XCTAssertFalse(contents.isEmpty)
        XCTAssertFalse(contents.contains { $0.range(of: Data("recognisable-value".utf8)) != nil })
    }

    func testAFileCantStandInForAnotherOrigin() throws {
        let profile = UUID()
        try store.set("sealed", for: "records", profileID: profile, origin: vault)
        let folder = directory.appendingPathComponent(profile.uuidString)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        try store.set("other", for: "records", profileID: profile, origin: "https://other.example")
        let others = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0 != file }
        let other = try XCTUnwrap(others.first)
        try FileManager.default.removeItem(at: folder.appendingPathComponent(other))
        try FileManager.default.copyItem(
            at: folder.appendingPathComponent(file), to: folder.appendingPathComponent(other))
        XCTAssertThrowsError(try store.value(for: "records", profileID: profile, origin: "https://other.example"))
    }

    func testAnUnreadableFileIsNeverTakenForAnEmptyStore() throws {
        let profile = UUID()
        try store.set("sealed", for: "records", profileID: profile, origin: vault)
        let folder = directory.appendingPathComponent(profile.uuidString)
        let name = try XCTUnwrap(FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        let file = folder.appendingPathComponent(name)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }

        XCTAssertThrowsError(try store.value(for: "records", profileID: profile, origin: vault))
        XCTAssertThrowsError(try store.set("other", for: "next", profileID: profile, origin: vault))

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        XCTAssertEqual(try store.value(for: "records", profileID: profile, origin: vault), "sealed")
        XCTAssertNil(try store.value(for: "next", profileID: profile, origin: vault))
    }

    func testAnOriginCantKeepUnlimitedData() {
        let big = String(repeating: "x", count: BrowserVaultStore.maximumBytes + 1)
        XCTAssertThrowsError(try store.set(big, for: "records", profileID: UUID(), origin: vault)) { error in
            XCTAssertEqual(error as? BrowserVaultStore.Failure, .tooLarge)
        }
    }

    func testAnUpdateKeepsEveryChangeOrNone() async throws {
        let profile = UUID()
        let bridge = bridge(profile)
        try store.set("kept", for: "a", profileID: profile, origin: vault)
        _ = try await post(
            ["op": "update", "entries": ["a": NSNull(), "b": "one", "c": "two"] as [String: Any]], to: bridge
        ).get()
        XCTAssertEqual(try store.keys(profileID: profile, origin: vault), ["b", "c"])

        let big = String(repeating: "x", count: BrowserVaultStore.maximumBytes)
        let refused = try await post(
            ["op": "update", "entries": ["b": NSNull(), "d": big] as [String: Any]], to: bridge)
        XCTAssertEqual(refusal(refused), .unavailable)
        XCTAssertEqual(try store.keys(profileID: profile, origin: vault), ["b", "c"])
    }

    func testTheVaultKeyNeverLeavesCrest() async throws {
        let profile = UUID()
        let bridge = bridge(profile)
        let id = try text(try await post(["op": "keyEnsure"], to: bridge))
        let again = try text(try await post(["op": "keyEnsure"], to: bridge))
        XCTAssertEqual(again, id)
        let sealed = try text(
            try await post(["op": "seal", "value": base64("a secret"), "ad": base64("record")], to: bridge))
        let opened = try text(try await post(["op": "open", "value": sealed, "ad": base64("record")], to: bridge))
        XCTAssertEqual(Data(base64Encoded: opened), Data("a secret".utf8))
        _ = try await post(["op": "put", "key": "records", "value": sealed], to: bridge).get()
        let list = try await post(["op": "list"], to: bridge).get()
        let listed = try XCTUnwrap(list as? [String])
        let got = try text(try await post(["op": "get", "key": "records"], to: bridge))

        let key = try XCTUnwrap(keychain.vaultKeys.first)
        XCTAssertEqual(keychain.vaultKeys.count, 1)
        let item = try XCTUnwrap(
            keychain.items.first { $0[kSecAttrService] as? String == "com.pauldavis.crest.vault-key" })
        XCTAssertEqual(
            item[kSecAttrAccessible] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        XCTAssertEqual(item[kSecAttrSynchronizable] as? Bool, false)
        let forms = [
            key, Data(key.base64EncodedString().utf8),
            Data(key.map { String(format: "%02x", $0) }.joined().utf8),
        ]
        let replies = [id, sealed, opened, got] + listed
        for form in forms {
            XCTAssertFalse(replies.contains { Data($0.utf8).range(of: form) != nil })
            XCTAssertFalse(try files().contains { $0.range(of: form) != nil })
        }
        XCTAssertFalse(replies.contains { Data(base64Encoded: $0)?.range(of: key) != nil })
    }

    func testSealedValuesOpenOnlyInTheirSpaceOriginAndBinding() async throws {
        let profile = UUID()
        let sealed = try text(
            try await post(["op": "seal", "value": base64("a secret"), "ad": base64("record")], to: bridge(profile)))
        let elsewhere = [
            (bridge(profile), "https://other.example", "record"), (bridge(UUID()), vault, "record"),
            (bridge(profile), vault, "another record"),
        ]
        for (bridge, origin, binding) in elsewhere {
            let opened = try await post(
                ["op": "open", "value": sealed, "ad": base64(binding)], to: bridge, from: origin)
            XCTAssertEqual(refusal(opened), .invalid)
        }
    }

    func testDeletingASpaceForgetsItsValuesAndKeys() async throws {
        let profile = UUID()
        let kept = UUID()
        try store.set("sealed", for: "records", profileID: profile, origin: vault)
        let id = try text(try await post(["op": "keyEnsure"], to: bridge(profile)))
        _ = try await post(["op": "keyEnsure"], to: bridge(profile), from: "https://other.example").get()
        _ = try await post(["op": "keyEnsure"], to: bridge(kept)).get()
        let sealed = try text(try await post(["op": "seal", "value": base64("a"), "ad": ""], to: bridge(profile)))
        XCTAssertEqual(keychain.vaultKeys.count, 3)

        await store.removeAll(profileID: profile)
        XCTAssertNil(try store.value(for: "records", profileID: profile, origin: vault))
        XCTAssertEqual(keychain.vaultKeys.count, 1)
        XCTAssertNotNil(id)
        let unopened = try await post(["op": "open", "value": sealed, "ad": ""], to: bridge(profile))
        XCTAssertEqual(refusal(unopened), .denied)
        let refused = try await post(["op": "keyEnsure"], to: bridge(profile))
        XCTAssertEqual(refusal(refused), .denied)
        XCTAssertEqual(keychain.vaultKeys.count, 1)
        let stays = try await post(["op": "keyEnsure"], to: bridge(kept)).get()
        XCTAssertNotNil(stays)
        XCTAssertEqual(
            keychain.items.filter { $0[kSecAttrService] as? String == "com.pauldavis.crest.vault-store" }.count, 0)
    }

    func testACallStillRunningWhenASpaceIsDeletedLeavesNothingBehind() async throws {
        let profile = UUID()
        let running = bridge(profile)
        let hold = keychain.holdNextRead()
        let put = running.enqueue(
            try XCTUnwrap(BrowserVaultStoreBridge.call(in: Data(#"{"op":"put","key":"k","value":"v"}"#.utf8))),
            origin: vault)
        let seal = running.enqueue(
            try XCTUnwrap(BrowserVaultStoreBridge.call(in: Data(#"{"op":"seal","value":"YQ==","ad":""}"#.utf8))),
            origin: vault)
        await Task.detached { Self.wait(for: hold.entered) }.value

        let store = store
        let removal = Task.detached { await store.removeAll(profileID: profile) }
        let other = bridge(profile)
        var probe = try await post(["op": "open", "value": "!", "ad": ""], to: other)
        for _ in 0..<200 where refusal(probe) != .denied {
            try await Task.sleep(for: .milliseconds(5))
            probe = try await post(["op": "open", "value": "!", "ad": ""], to: other)
        }
        XCTAssertEqual(refusal(probe), .denied)
        let late = try await post(["op": "put", "key": "late", "value": "v"], to: other)
        XCTAssertEqual(refusal(late), .denied)
        hold.proceed.signal()
        await removal.value
        _ = await put.value
        _ = await seal.value

        XCTAssertTrue(try files().isEmpty)
        XCTAssertTrue(keychain.items.isEmpty)
    }

    func testDeletingAPrimarySpaceKeepsTheStoreItsSubSpacesShare() async throws {
        let group = UUID()
        let sealed = try text(try await post(["op": "seal", "value": base64("a"), "ad": ""], to: bridge(group)))
        try store.set("kept", for: "records", profileID: group, origin: vault)
        let deletion = SpaceDeletionState(
            id: UUID(), spaceID: UUID(), profileID: group, erasedProfileIDs: nil, successorID: UUID(), erasing: [])

        await store.removeAll(for: deletion)
        let opened = try text(try await post(["op": "open", "value": sealed, "ad": ""], to: bridge(group)))
        XCTAssertEqual(Data(base64Encoded: opened), Data("a".utf8))
        XCTAssertEqual(try store.value(for: "records", profileID: group, origin: vault), "kept")
        store.endRemoval(for: deletion)
        let listed = try await post(["op": "list"], to: bridge(group)).get()
        XCTAssertEqual(listed as? [String], ["records"])
    }

    func testAnErasedProfileIsRefusedOnlyWhileItsDeletionLasts() async throws {
        let profile = UUID()
        let id = try text(try await post(["op": "keyEnsure"], to: bridge(profile)))
        let deletion = SpaceDeletionState(
            id: UUID(), spaceID: UUID(), profileID: profile, erasedProfileIDs: [profile], successorID: nil,
            erasing: [profile])

        await store.removeAll(for: deletion)
        let refused = try await post(["op": "keyEnsure"], to: bridge(profile))
        XCTAssertEqual(refusal(refused), .denied)
        XCTAssertTrue(keychain.vaultKeys.isEmpty)
        store.endRemoval(for: deletion)
        let remade = try text(try await post(["op": "keyEnsure"], to: bridge(profile)))
        XCTAssertNotEqual(remade, id)
    }

    func testABridgeAnswersItsCallsInTheOrderTheyCame() async throws {
        let profile = UUID()
        let bridge = bridge(profile)
        let hold = keychain.holdNextRead()
        let calls = [
            #"{"op":"keyEnsure"}"#, #"{"op":"put","key":"k","value":"a"}"#, #"{"op":"put","key":"k","value":"b"}"#,
            #"{"op":"get","key":"k"}"#,
        ]
        let answers = try calls.map { json in
            bridge.enqueue(try XCTUnwrap(BrowserVaultStoreBridge.call(in: Data(json.utf8))), origin: vault)
        }
        await Task.detached { Self.wait(for: hold.entered) }.value
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(try store.value(for: "k", profileID: profile, origin: vault))
        hold.proceed.signal()
        let got = await answers[3].value
        XCTAssertEqual(try got.get() as? String, "b")
        XCTAssertEqual(try store.value(for: "k", profileID: profile, origin: vault), "b")
    }

    func testASealOrOpenAboveOneMebibyteIsRefused() async throws {
        let bridge = bridge(UUID())
        let most = Data(count: BrowserVaultKey.maximumBytes).base64EncodedString()
        let sealed = try text(try await post(["op": "seal", "value": most, "ad": ""], to: bridge))
        let opened = try await post(["op": "open", "value": sealed, "ad": ""], to: bridge).get()
        XCTAssertNotNil(opened)

        let over = Data(count: BrowserVaultKey.maximumBytes + 1).base64EncodedString()
        let sealedOver = try await post(["op": "seal", "value": over, "ad": ""], to: bridge)
        XCTAssertEqual(refusal(sealedOver), .tooBig)
        let longer = Data(count: BrowserVaultKey.maximumBytes + BrowserVaultKey.sealingBytes + 3).base64EncodedString()
        let openedLonger = try await post(["op": "open", "value": longer, "ad": ""], to: bridge)
        XCTAssertEqual(refusal(openedLonger), .tooBig)
        let garbled = try await post(["op": "seal", "value": "not base64!", "ad": ""], to: bridge)
        XCTAssertEqual(refusal(garbled), .invalid)
    }

    func testOnlyAVaultFrameInAnAllowedPageGetsThrough() {
        let access = BrowserVaultAccess(embedders: ["https://seven.sliccy.ai"], vaults: [vault])
        XCTAssertTrue(access.allows(frame: vault, inPage: "https://seven.sliccy.ai"))
        XCTAssertFalse(access.allows(frame: "https://seven.sliccy.ai", inPage: "https://seven.sliccy.ai"))
        XCTAssertFalse(access.allows(frame: vault, inPage: "https://evil.example"))
        XCTAssertFalse(access.allows(frame: vault, inPage: nil))
        XCTAssertFalse(access.offers(toPage: "https://evil.example"))
    }

    func testOnlyAVaultWindowAnAllowedPageOfTheSpaceOpenedGetsThrough() {
        let access = BrowserVaultAccess(embedders: ["https://seven.sliccy.ai"], vaults: [vault])
        let profile = UUID()
        func window(openedBy origin: String?, in openerProfile: UUID? = nil, at page: String? = nil)
            -> BrowserVaultCaller
        {
            BrowserVaultCaller(
                origin: vault, isMainFrame: true, pageOrigin: page ?? vault,
                opener: openerProfile.map { BrowserVaultOpener(origin: origin, profileID: $0) })
        }
        XCTAssertTrue(access.allows(window(openedBy: "https://seven.sliccy.ai", in: profile), inProfile: profile))
        XCTAssertFalse(access.allows(window(openedBy: nil), inProfile: profile))
        XCTAssertFalse(access.allows(window(openedBy: "https://evil.example", in: profile), inProfile: profile))
        XCTAssertFalse(access.allows(window(openedBy: nil, in: profile), inProfile: profile))
        XCTAssertFalse(access.allows(window(openedBy: "https://seven.sliccy.ai", in: UUID()), inProfile: profile))
        XCTAssertFalse(
            access.allows(
                window(openedBy: "https://seven.sliccy.ai", in: profile, at: "https://evil.example"),
                inProfile: profile))
        let frame = BrowserVaultCaller(
            origin: "https://evil.example", isMainFrame: false, pageOrigin: vault,
            opener: BrowserVaultOpener(origin: "https://seven.sliccy.ai", profileID: profile))
        XCTAssertFalse(access.allows(frame, inProfile: profile))
    }

    func testTheWindowAndTheFrameShareOneStoreAndKey() async throws {
        let profile = UUID()
        let access = BrowserVaultAccess(embedders: ["https://seven.sliccy.ai"], vaults: [vault])
        let frame = BrowserVaultCaller(
            origin: vault, isMainFrame: false, pageOrigin: "https://seven.sliccy.ai", opener: nil)
        let window = BrowserVaultCaller(
            origin: vault, isMainFrame: true, pageOrigin: vault,
            opener: BrowserVaultOpener(origin: "https://seven.sliccy.ai", profileID: profile))
        XCTAssertTrue(access.allows(frame, inProfile: profile))
        XCTAssertTrue(access.allows(window, inProfile: profile))

        let bridge = bridge(profile)
        let sealed = try text(
            try await post(["op": "seal", "value": base64("a"), "ad": ""], to: bridge, from: frame.origin))
        _ = try await post(["op": "put", "key": "records", "value": sealed], to: bridge, from: frame.origin).get()
        let got = try text(try await post(["op": "get", "key": "records"], to: bridge, from: window.origin))
        let opened = try text(try await post(["op": "open", "value": got, "ad": ""], to: bridge, from: window.origin))
        XCTAssertEqual(Data(base64Encoded: opened), Data("a".utf8))
    }
}
