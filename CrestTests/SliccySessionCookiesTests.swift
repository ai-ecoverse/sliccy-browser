#if SLICCY
    import Security
    import WebKit
    import XCTest

    @testable import Crest

    /// Session cookies sign people in, so what is saved of them must come back
    /// whole, stay sealed and with its profile, and never outlive signing out,
    /// clearing or erasing. No assertion prints a cookie.
    @MainActor
    final class SliccySessionCookiesTests: XCTestCase {
        // MARK: - Types

        /// The Keychain, which a test can lock as before the first unlock, or
        /// have refuse new items.
        private final class MemoryKeychain: SecurityCredentialKeychainClient, @unchecked Sendable {
            private let lock = NSLock()
            private var items: [String: Data] = [:]
            private var locked = false
            private var refuses = false

            var isLocked: Bool {
                get { lock.withLock { locked } }
                set { lock.withLock { locked = newValue } }
            }
            var refusesItems: Bool {
                get { lock.withLock { refuses } }
                set { lock.withLock { refuses = newValue } }
            }
            var count: Int { lock.withLock { items.count } }

            func removeAll() { lock.withLock { items = [:] } }

            private func account(_ query: [CFString: Any]) -> String { query[kSecAttrAccount] as? String ?? "" }

            func copyMatching(_ query: [CFString: Any]) -> (status: OSStatus, result: CFTypeRef?) {
                lock.withLock {
                    if locked { return (errSecInteractionNotAllowed, nil) }
                    guard let data = items[account(query)] else { return (errSecItemNotFound, nil) }
                    return (errSecSuccess, data as CFData)
                }
            }

            func update(_: [CFString: Any], attributes _: [CFString: Any]) -> OSStatus { errSecSuccess }

            func add(_ attributes: [CFString: Any]) -> OSStatus {
                lock.withLock {
                    if refuses { return errSecNotAvailable }
                    items[account(attributes)] = attributes[kSecValueData] as? Data
                    return errSecSuccess
                }
            }

            func delete(_ query: [CFString: Any]) -> OSStatus {
                lock.withLock { items[account(query)] = nil }
                return errSecSuccess
            }
        }

        /// A store's cookies in memory, which can stall on setting one and on
        /// being read.
        private final class MemoryCookieStore: SliccyCookieStore {
            private var kept: [SliccySavedCookie.Identity: HTTPCookie] = [:]
            private var changed: (@MainActor () -> Void)?
            private var stalled: CheckedContinuation<Void, Never>?
            private var stalledReads: [CheckedContinuation<Void, Never>] = []
            var stallsReads = false
            /// How many cookies it sets before it stalls.
            var stallsAfter: Int?
            private(set) var writes = 0
            private(set) var deletions = 0
            var all: [HTTPCookie] { Array(kept.values) }
            var isStalled: Bool { stalled != nil }

            var isReadStalled: Bool { !stalledReads.isEmpty }

            func cookies() async -> [HTTPCookie] {
                if stallsReads { await withCheckedContinuation { stalledReads.append($0) } }
                return all
            }

            func endReadStall() {
                stallsReads = false
                for read in stalledReads { read.resume() }
                stalledReads = []
            }

            func set(_ cookie: HTTPCookie) async {
                if let left = stallsAfter {
                    if left == 0 { await withCheckedContinuation { stalled = $0 } }
                    stallsAfter = left - 1
                }
                put(cookie)
            }

            func delete(_ cookie: HTTPCookie) async { remove(cookie.name) }

            func observe(_ changed: (@MainActor () -> Void)?) { self.changed = changed }

            func put(_ cookie: HTTPCookie) {
                writes += 1
                kept[SliccySavedCookie.Identity(cookie)] = cookie
                changed?()
            }

            func remove(_ name: String) {
                if kept.keys.contains(where: { $0.name == name }) { deletions += 1 }
                kept = kept.filter { $0.key.name != name }
                changed?()
            }

            func has(_ name: String, value: String) -> Bool { all.contains { $0.name == name && $0.value == value } }

            func endStall() {
                stallsAfter = nil
                stalled?.resume()
                stalled = nil
            }
        }

        // MARK: - Variables

        private var directory: URL!
        private let keychain = MemoryKeychain()
        private let storeID = UUID()

        // MARK: - Actions - Fixtures

        override func setUp() async throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        }

        override func tearDown() async throws {
            try? FileManager.default.removeItem(at: directory)
        }

        private func file(_ id: UUID? = nil) -> SliccySessionCookieFile {
            SliccySessionCookieFile(storeID: id ?? storeID, directory: directory, keychain: keychain)
        }

        /// A jar that saves new cookies only when it is flushed, so what is
        /// saved without that was saved at once.
        private func jar(_ store: MemoryCookieStore, restoreLimit: Duration = .seconds(60)) -> SliccySessionCookieJar {
            SliccySessionCookieJar(
                file: file(), store: store,
                timing: .init(restoreLimit: restoreLimit, saveDelay: .seconds(600), unlockRetry: .milliseconds(5)))
        }

        private func cookie(_ name: String, _ value: String, _ more: [HTTPCookiePropertyKey: Any] = [:]) -> HTTPCookie {
            let properties: [HTTPCookiePropertyKey: Any] = [
                .name: name, .value: value, .domain: "example.com", .path: "/",
            ]
            guard let cookie = HTTPCookie(properties: properties.merging(more) { $1 }) else {
                preconditionFailure("The fixture's cookie isn't one.")
            }
            return cookie
        }

        private func savedNames(_ id: UUID? = nil) async -> Set<String> {
            guard case .cookies(let cookies) = await file(id).read() else { return [] }
            return Set(cookies.map(\.identity.name))
        }

        private func waitUntil(
            _ what: String, line: UInt = #line, _ holds: @MainActor () async -> Bool
        ) async {
            for _ in 0..<1000 {
                if await holds() { return }
                try? await Task.sleep(for: .milliseconds(5))
            }
            XCTFail("Never happened: \(what)", line: line)
        }

        private func restored(_ jar: SliccySessionCookieJar) async {
            await withCheckedContinuation { continuation in jar.whenRestored { continuation.resume() } }
        }

        /// Saves `cookies` as a run of the app that has quit since.
        private func save(_ cookies: [HTTPCookie]) async {
            let store = MemoryCookieStore()
            for cookie in cookies { store.put(cookie) }
            let jar = jar(store)
            await waitUntil("the first save") {
                await jar.flush()
                return file().exists
            }
        }

        // MARK: - Actions - Tests

        func testEveryAttributeComesBackAndCookiesWithADateAreLeftToWebKit() async throws {
            let httpOnly = HTTPCookiePropertyKey("HttpOnly")
            let partition = HTTPCookiePropertyKey("StoragePartition")
            let cookies = [
                cookie("host", "one", [.secure: "TRUE", httpOnly: "TRUE", .sameSitePolicy: "lax", .path: "/in"]),
                cookie("domain", "two", [.domain: ".example.com", .sameSitePolicy: "strict"]),
                cookie(
                    "partitioned", "three",
                    [.secure: "TRUE", .sameSitePolicy: "none", partition: "https://top.example"]),
            ]
            await save(cookies + [cookie("dated", "four", [.expires: Date(timeIntervalSinceNow: 3600)])])
            let sealed = try Data(contentsOf: directory.appendingPathComponent(storeID.uuidString))
            XCTAssertNil(sealed.range(of: Data("example.com".utf8)))

            let store = MemoryCookieStore()
            await restored(jar(store))
            XCTAssertEqual(store.all.count, cookies.count)
            for cookie in cookies {
                let back = try XCTUnwrap(store.all.first { $0.name == cookie.name })
                XCTAssertTrue(back.value == cookie.value, cookie.name)
                XCTAssertEqual(back.domain, cookie.domain)
                XCTAssertEqual(back.path, cookie.path)
                XCTAssertEqual(back.isSecure, cookie.isSecure)
                XCTAssertEqual(back.isHTTPOnly, cookie.isHTTPOnly)
                XCTAssertEqual(back.sameSitePolicy, cookie.sameSitePolicy)
                XCTAssertEqual(back.properties?[partition] as? String, cookie.properties?[partition] as? String)
                XCTAssertTrue(back.isSessionOnly)
            }
        }

        func testACookieTheStoreAlreadyHasIsNotReplaced() async {
            await save([cookie("login", "old"), cookie("other", "saved")])
            let store = MemoryCookieStore()
            store.put(cookie("login", "new"))
            await restored(jar(store))
            XCTAssertTrue(store.has("login", value: "new"))
            XCTAssertTrue(store.has("other", value: "saved"))
        }

        /// Nothing flushes here, as nothing would in a crash.
        func testSigningOutIsSavedAtOnce() async {
            await save([cookie("login", "in"), cookie("other", "stays")])
            let store = MemoryCookieStore()
            let jar = jar(store)
            await restored(jar)
            store.remove("login")
            await waitUntil("the deleted cookie left the file") { await savedNames() == ["other"] }
        }

        /// Observed changes during a restore must not leave half the cookies.
        func testACrashHalfwayThroughRestoringLeavesTheFileWhole() async {
            await save([cookie("one", "1"), cookie("two", "2"), cookie("three", "3")])
            let store = MemoryCookieStore()
            store.stallsAfter = 1
            let jar = jar(store)
            var loaded = false
            jar.whenRestored { loaded = true }
            await waitUntil("the restore stalled") { store.isStalled }
            await jar.flush()
            let names = await savedNames()
            XCTAssertEqual(names, ["one", "two", "three"])
            XCTAssertFalse(loaded)
            store.endStall()
            await waitUntil("the page loaded") { loaded }
            XCTAssertEqual(store.all.count, 3)
        }

        func testPagesOpenWithoutCookiesThatTakeTooLongAndTheFileGoes() async {
            await save([cookie("one", "1"), cookie("two", "2")])
            let store = MemoryCookieStore()
            store.stallsAfter = 0
            await restored(jar(store, restoreLimit: .milliseconds(50)))
            XCTAssertTrue(store.all.isEmpty)
            XCTAssertFalse(file().exists)
            store.endStall()
        }

        /// The write the restore gave up on still lands, after the person
        /// cleared the site's data.
        func testACookieThatLandsAfterAClearingIsTakenBack() async {
            await save([cookie("login", "old")])
            let store = MemoryCookieStore()
            store.stallsAfter = 0
            let jar = jar(store, restoreLimit: .milliseconds(50))
            await restored(jar)
            await jar.clearing { store.remove("login") }
            store.endStall()
            await waitUntil("the write landed and was undone") { store.deletions == 1 && store.all.isEmpty }
            await jar.flush()
            XCTAssertFalse(file().exists)
        }

        func testACookieThatLandsLateLeavesTheSitesNewerOne() async {
            await save([cookie("login", "old")])
            let store = MemoryCookieStore()
            store.stallsAfter = 0
            let jar = jar(store, restoreLimit: .milliseconds(50))
            await restored(jar)
            store.put(cookie("login", "new"))
            await jar.flush()
            store.endStall()
            await waitUntil("the write landed and was undone") {
                store.writes == 3 && store.has("login", value: "new")
            }
            await jar.flush()
            let names = await savedNames()
            XCTAssertEqual(names, ["login"])
        }

        /// The app goes to the background while the read a change began is
        /// still under way.
        func testAFlushWaitsForAFreshRead() async {
            await save([cookie("login", "in")])
            let store = MemoryCookieStore()
            let jar = jar(store)
            await restored(jar)
            await jar.flush()
            store.stallsReads = true
            store.remove("login")
            store.put(cookie("other", "1"))
            await waitUntil("the read began") { store.isReadStalled }
            var flushed = false
            let flush = Task {
                await jar.flush()
                flushed = true
            }
            try? await Task.sleep(for: .milliseconds(30))
            XCTAssertFalse(flushed)
            store.endReadStall()
            await flush.value
            let names = await savedNames()
            XCTAssertEqual(names, ["other"])
        }

        func testADeviceNotUnlockedYetKeepsTheFileAndRestoresLater() async {
            await save([cookie("login", "in")])
            keychain.isLocked = true
            let store = MemoryCookieStore()
            let jar = jar(store, restoreLimit: .milliseconds(100))
            var loaded = false
            jar.whenRestored { loaded = true }
            try? await Task.sleep(for: .milliseconds(300))
            XCTAssertTrue(file().exists)
            XCTAssertFalse(loaded)
            keychain.isLocked = false
            await waitUntil("the page loaded") { loaded }
            XCTAssertTrue(store.has("login", value: "in"))
        }

        func testAFileNoKeyOpensIsDeleted() async throws {
            await save([cookie("login", "in")])
            // Another profile's file doesn't open here either.
            let other = UUID()
            try FileManager.default.copyItem(
                at: directory.appendingPathComponent(storeID.uuidString),
                to: directory.appendingPathComponent(other.uuidString))
            let names = await savedNames(other)
            XCTAssertTrue(names.isEmpty)
            XCTAssertFalse(file(other).exists)

            keychain.removeAll()
            let store = MemoryCookieStore()
            await restored(jar(store))
            XCTAssertTrue(store.all.isEmpty)
            XCTAssertFalse(file().exists)
        }

        func testAFileThatCannotBeReplacedIsDeleted() async {
            await save([cookie("login", "in")])
            let store = MemoryCookieStore()
            let jar = jar(store)
            await restored(jar)
            await waitUntil("the save after the restore") {
                file().exists && keychain.count == 1
            }
            await jar.flush()
            keychain.removeAll()
            keychain.refusesItems = true
            store.put(cookie("login", "again"))
            await waitUntil("the stale file went") { !file().exists }
        }

        func testClearingDeletesTheFileFirstAndKeepsWhatIsLeft() async {
            await save([cookie("cleared", "1"), cookie("left", "2")])
            let store = MemoryCookieStore()
            let jar = jar(store)
            let gone = await jar.clearing {
                store.remove("cleared")
                try? await Task.sleep(for: .milliseconds(30))
                await jar.flush()
                return !file().exists
            }
            XCTAssertTrue(gone)
            await waitUntil("what is left was saved") {
                await jar.flush()
                return await savedNames() == ["left"]
            }
        }

        func testErasingAProfileTakesItsFileAndKeyAndSavesNothingMore() async {
            await save([cookie("login", "in")])
            let store = MemoryCookieStore()
            let jar = jar(store)
            await restored(jar)
            jar.erase()
            store.put(cookie("login", "again"))
            try? await Task.sleep(for: .milliseconds(30))
            await jar.flush()
            XCTAssertFalse(file().exists)
            XCTAssertEqual(keychain.count, 0)
        }

        func testOnlyProfilesWithTabsKeepTheirCookies() async {
            await save([cookie("login", "in")])
            let cookies = SliccySessionCookies(directory: directory, keychain: keychain) { $0 }
            cookies.keepOnly(profiles: [storeID])
            XCTAssertTrue(file().exists)
            cookies.keepOnly(profiles: [UUID()])
            XCTAssertFalse(file().exists)
            XCTAssertEqual(keychain.count, 0)
        }

        func testClearingOnlyHistoryKeepsTheCookies() async {
            await save([cookie("login", "in")])
            let binding = WebKitEngineBinding(keepsProfilesInMemory: true)
            binding.sessionCookies = SliccySessionCookies(directory: directory, keychain: keychain) { $0 }
            await binding.erasing([.history, .cache], of: storeID) {}
            XCTAssertTrue(file().exists)
            await binding.erasing([.history, .siteData], of: storeID) {}
            XCTAssertFalse(file().exists)
        }

        /// WebKit's own stores: one on disk is saved as its cookies change, and
        /// one in memory, as a private window's, never is.
        func testOnlyAStoreOnDiskIsSaved() async throws {
            let cookies = SliccySessionCookies(directory: directory, keychain: keychain) { $0 }
            let privateID = UUID()
            let inMemory = WKWebsiteDataStore.nonPersistent()
            cookies.storeOpened(inMemory, forProfile: privateID)
            await inMemory.httpCookieStore.setCookie(cookie("private", "1"))

            var onDisk: WKWebsiteDataStore? = WKWebsiteDataStore(forIdentifier: storeID)
            cookies.storeOpened(try XCTUnwrap(onDisk), forProfile: storeID)
            await onDisk?.httpCookieStore.setCookie(cookie("login", "1"))
            await onDisk?.httpCookieStore.setCookie(cookie("other", "1"))
            await waitUntil("WebKit's cookies were saved") { await savedNames() == ["login", "other"] }
            await onDisk?.httpCookieStore.deleteCookie(cookie("login", "1"))
            await waitUntil("WebKit's deletion was saved") { await savedNames() == ["other"] }
            let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            XCTAssertEqual(files, [storeID.uuidString])
            cookies.forget(profile: storeID)
            onDisk = nil
            await waitUntil("WebKit removed the store") {
                try? await WKWebsiteDataStore.remove(forIdentifier: storeID)
                return await !WKWebsiteDataStore.allDataStoreIdentifiers.contains(storeID)
            }
        }
    }
#endif
