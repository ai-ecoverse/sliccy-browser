#if SLICCY
    import CloudKit
    import XCTest

    @testable import CrestMobile

    /// Sliccy Browser's tab sharing with Sliccy on the Mac: nothing reaches
    /// iCloud while the person keeps sync off, only unlocked Spaces are
    /// shared, a tab sent here is acknowledged only once it opened, and a page
    /// of changes that failed is read again.
    @MainActor
    final class SliccyTabSharingTests: XCTestCase {
        // MARK: - Static Variables

        private static let pad = "0b9b6f1e-2c3d-4e5f-8a9b-0c1d2e3f4a5b"
        private static let mac = "6f1e0c7a-8d55-4c1b-9a51-1f9e1d2c3b4a"

        // MARK: - Actions - Tests

        func testSyncTurnedOffTransfersNoTabsAndRemovesThisDevicesRecord() async throws {
            let database = SliccyMemoryTabDatabase()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            var allowed = SliccySharingAuthorization.off
            sharing.attach(browser: makeBrowser(), database: database, authorization: { allowed })

            await sharing.sync()
            let sent = await sharing.send(URL(string: "https://example.com/")!, title: "", to: Self.mac)

            XCTAssertFalse(sent)
            XCTAssertTrue(database.saves.isEmpty)
            XCTAssertTrue(database.asked.isEmpty, "nothing is fetched while sync is off")
            XCTAssertEqual(database.deletes.map(\.recordName), ["device:\(Self.pad)"])

            allowed = .allowed
            await sharing.sync()
            XCTAssertEqual(database.saves.map(\.recordID.recordName), ["device:\(Self.pad)"])

            allowed = .off
            await sharing.sync()
            XCTAssertNil(database.records["device:\(Self.pad)"])
            XCTAssertTrue(sharing.devices.isEmpty)
        }

        func testAPendingAccountDecisionTransfersNothingAndForgetsTheLastAccount() async throws {
            let database = SliccyMemoryTabDatabase()
            let mac = try SliccySharedTabCodec.deviceRecord(
                device: Self.mac, platform: "mac", modifiedAt: Date(),
                payload: .init(
                    name: "Mac",
                    groups: [
                        .init(
                            id: "i", name: "seven",
                            tabs: [.init(id: "t", url: "https://e.test/", title: "", active: nil)])
                    ]))
            database.records[mac.recordID.recordName] = mac
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            var allowed = SliccySharingAuthorization.allowed
            sharing.attach(browser: makeBrowser(), database: database, authorization: { allowed })
            await sharing.sync()
            XCTAssertEqual(sharing.macs.map(\.id), [Self.mac])

            // The account changed and the person hasn't settled it: nothing is
            // read from or written to the new account, not even a deletion.
            sharing.accountDidChange()
            allowed = .paused
            let asked = database.asked.count
            let saved = database.saves.count
            await sharing.sync()
            let sent = await sharing.send(URL(string: "https://example.com/")!, title: "", to: Self.mac)
            XCTAssertFalse(sent)
            XCTAssertEqual(database.asked.count, asked)
            XCTAssertEqual(database.saves.count, saved)
            XCTAssertTrue(database.deletes.isEmpty)
            XCTAssertTrue(sharing.devices.isEmpty, "the last account's devices are forgotten")

            // Once the core syncs with the account, sharing reads its zone from the start.
            allowed = .allowed
            await sharing.sync()
            XCTAssertNil(database.asked.last ?? nil, "the last account's change token is dropped")
            XCTAssertEqual(database.saves.count, saved + 1, "this device publishes to the account afresh")
        }

        func testSharingFollowsTheCoresSyncWithTheCurrentAccount() async throws {
            let core = CrestCore()
            let cloudSync = BrowserCloudSyncController(
                core: core, configuration: nil, remoteService: nil, transportFactory: nil)
            // A device that can't reach iCloud never syncs with an account.
            XCTAssertNotEqual(SliccySharingAuthorization.of(cloudSync, core: core), .allowed)
            cloudSync.isEnabled = false
            XCTAssertEqual(SliccySharingAuthorization.of(cloudSync, core: core), .off)
        }

        func testAnAccountChangeDuringAFetchKeepsNothingAndWritesNothing() async throws {
            let database = SliccyMemoryTabDatabase()
            let request = try sentRequest("5d1c9a1e-0000-4000-8000-000000000002")
            database.records[request.recordID.recordName] = request
            database.records["device:\(Self.mac)"] = try macRecord()
            let browser = makeBrowser()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            sharing.attach(browser: browser, database: database, authorization: { .allowed })
            // The account changes while the fetch waits for iCloud.
            database.whileFetching = { sharing.accountDidChange() }

            await sharing.sync()

            XCTAssertTrue(database.saves.isEmpty, "nothing is published after the account changed")
            XCTAssertTrue(database.deletes.isEmpty)
            XCTAssertTrue(sharing.devices.isEmpty, "the old account's page isn't kept")
            XCTAssertFalse(try opened("https://example.com/sent", in: browser))
        }

        func testSyncTurnedOffDuringAFetchStopsThatSyncAndWithdraws() async throws {
            let database = SliccyMemoryTabDatabase()
            let request = try sentRequest("5d1c9a1e-0000-4000-8000-000000000003")
            database.records[request.recordID.recordName] = request
            let browser = makeBrowser()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            var allowed = SliccySharingAuthorization.allowed
            sharing.attach(browser: browser, database: database, authorization: { allowed })
            // Sync turns off while the fetch waits, and the preference's own
            // sync asks to run then.
            database.whileFetching = {
                allowed = .off
                await sharing.sync()
            }

            await sharing.sync()

            XCTAssertTrue(database.saves.isEmpty)
            XCTAssertFalse(try opened("https://example.com/sent", in: browser))
            XCTAssertEqual(
                database.deletes.map(\.recordName), ["device:\(Self.pad)"],
                "the sync asked for meanwhile runs once this one ends, and withdraws")
        }

        func testAPauseWithinTheAccountDoesntOpenADeliveredTabAgain() async throws {
            let database = SliccyMemoryTabDatabase()
            let request = try sentRequest("5d1c9a1e-0000-4000-8000-000000000004")
            database.records[request.recordID.recordName] = request
            let browser = makeBrowser()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            var allowed = SliccySharingAuthorization.allowed
            sharing.attach(browser: browser, database: database, authorization: { allowed })
            // The tab opens, but iCloud doesn't take the deletion.
            database.failsDeletes = true
            await sharing.sync()
            XCTAssertEqual(try openedCount("https://example.com/sent", in: browser), 1)

            // Space sync fails for a while, then recovers with a full refetch.
            allowed = .paused
            await sharing.sync()
            allowed = .allowed
            database.failsDeletes = false
            database.expiresTokenOnce = true
            await sharing.sync()

            XCTAssertEqual(try openedCount("https://example.com/sent", in: browser), 1)
            XCTAssertNil(database.records[request.recordID.recordName], "the delivery is acknowledged at last")
        }

        func testOnlyUnlockedSpacesAreShared() async throws {
            let database = SliccyMemoryTabDatabase()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            sharing.attach(
                browser: makeBrowser(locked: true), database: database, authorization: { .allowed })

            await sharing.sync()

            let record = try XCTUnwrap(database.records["device:\(Self.pad)"])
            guard case .device(let device) = SliccySharedTabCodec.decode(record) else {
                return XCTFail("The device record doesn't decode")
            }
            XCTAssertEqual(device.groups.map(\.name), ["Work"])
            XCTAssertEqual(device.groups.first?.tabs.map(\.url), ["https://example.com/work"])
        }

        /// What an organization manages leaves the device by no tab sharing,
        /// and a tab another device sends never lands beside it, not even when
        /// that Space is the one shown or named.
        func testTheManagedSpaceSharesNothingAndTakesNoTabSentHere() async throws {
            let database = SliccyMemoryTabDatabase()
            let own = SpaceState.Seed(
                name: "Own",
                tabs: [TabState.Seed(title: "Own", url: URL(string: "https://example.com/own"), placement: .current)])
            var managed = SpaceState.Seed(
                name: "Work",
                tabs: [TabState.Seed(title: "Plan", url: URL(string: "https://intranet.example/"), placement: .current)]
            )
            managed.isManaged = true
            managed.settings.credentialPreferences.isEnabled = false
            let browser = BrowserStore(seed: SessionState.Seed(spaces: [own, managed]), showing: managed.id)
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            sharing.attach(browser: browser, database: database, authorization: { .allowed })
            let request = try SliccySharedTabCodec.requestRecord(
                .init(
                    id: "5d1c9a1e-0000-4000-8000-000000000005", targetDevice: Self.pad, sourceDevice: Self.mac,
                    createdAt: Date(),
                    payload: .init(
                        url: "https://example.com/sent", title: "", group: managed.id.uuidString.lowercased(),
                        from: "Mac")))
            database.records[request.recordID.recordName] = request

            await sharing.sync()

            let record = try XCTUnwrap(database.records["device:\(Self.pad)"])
            guard case .device(let device) = SliccySharedTabCodec.decode(record) else {
                return XCTFail("The device record doesn't decode")
            }
            XCTAssertEqual(device.groups.map(\.name), ["Own"])
            let spaces = browser.spaceModels
            XCTAssertTrue(spaces[0].tabs.models.contains { $0.url == "https://example.com/sent" })
            XCTAssertEqual(spaces[1].tabs.models.map(\.url), ["https://intranet.example/"])
        }

        func testATabSentHereIsAcknowledgedOnlyOnceItOpened() async throws {
            let database = SliccyMemoryTabDatabase()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            let request = try SliccySharedTabCodec.requestRecord(
                .init(
                    id: "5d1c9a1e-0000-4000-8000-000000000001", targetDevice: Self.pad, sourceDevice: Self.mac,
                    createdAt: Date(),
                    payload: .init(url: "https://example.com/sent", title: "", group: nil, from: "Mac")))
            database.records[request.recordID.recordName] = request

            // Every Space is locked, so no Space can take it: it stays for later.
            sharing.attach(
                browser: makeBrowser(locked: true, onlyLocked: true), database: database, authorization: { .allowed })
            await sharing.sync()
            await sharing.sync()
            XCTAssertNotNil(database.records[request.recordID.recordName])
            XCTAssertTrue(database.deletes.isEmpty)

            // In a window with an unlocked Space, the next sync opens it and deletes it.
            let browser = makeBrowser()
            sharing.windowDidBecomeActive(browser)
            await sharing.sync()
            XCTAssertNil(database.records[request.recordID.recordName])
            let space = try XCTUnwrap(browser.shownSpace)
            XCTAssertTrue(space.tabs.models.contains { $0.url == "https://example.com/sent" })
        }

        /// A tab sent here never goes to private browsing, nor to a window
        /// whose tabs go with it, nor to one that closed.
        func testATabSentHereOpensOnlyInAWindowThatKeepsIt() async throws {
            let database = SliccyMemoryTabDatabase()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            let app = makeBrowser()
            let shown = try XCTUnwrap(app.shownSpace)
            let temporary = try XCTUnwrap(app.makeTemporaryWindowStore(in: .init(space: shown)))
            let privateWindow = BrowserStore(
                seed: SessionState.Seed(spaces: [SpaceState.Seed(name: "Private", tabs: [])]), workspaceKind: .private)
            let closed = app.makeWindowStore()
            sharing.attach(browser: app, database: database, authorization: { .allowed })

            sharing.windowDidBecomeActive(closed)
            closed.close()
            sharing.windowDidBecomeActive(temporary)
            sharing.windowDidBecomeActive(privateWindow)
            let request = try sentRequest("5d1c9a1e-0000-4000-8000-000000000003")
            database.records[request.recordID.recordName] = request
            await sharing.sync()

            XCTAssertNil(database.records[request.recordID.recordName])
            XCTAssertTrue(try opened("https://example.com/sent", in: app))
            XCTAssertFalse(try opened("https://example.com/sent", in: temporary))
            XCTAssertFalse(try opened("https://example.com/sent", in: privateWindow))
            temporary.close()
            temporary.family.close()
        }

        func testAPageThatFailedIsReadAgain() async throws {
            let database = SliccyMemoryTabDatabase()
            let sharing = SliccyTabSharing(deviceID: Self.pad, deviceName: "iPad")
            sharing.attach(browser: makeBrowser(), database: database, authorization: { .allowed })
            database.failsNextPage = true

            await sharing.sync()
            await sharing.sync()

            XCTAssertEqual(database.asked, [nil, nil], "the failed page's token isn't committed")
        }

        func testAPayloadStaysWithinWhatEveryReaderTakes() throws {
            let query = String(repeating: "q", count: 6_000)
            let tabs = (0..<200).map {
                SliccySharedTab(id: "t\($0)", url: "https://example.com/\($0)?q=\(query)", title: "Tab", active: nil)
            }
            let payload = SliccySharedTabCodec.bounded(
                .init(name: "iPad", groups: [.init(id: "space", name: "Work", tabs: tabs)]))
            let record = try SliccySharedTabCodec.deviceRecord(
                device: Self.pad, platform: "ios", modifiedAt: Date(), payload: payload)

            let data = try XCTUnwrap(record.encryptedValues["payload"] as? Data)
            XCTAssertLessThanOrEqual(data.count, SliccySharedTabCodec.maxPayloadBytes)
            XCTAssertGreaterThan(payload.groups[0].tabs.count, 50)
            XCTAssertNotNil(SliccySharedTabCodec.decode(record))
        }

        /// On a Mac with both apps, its name means Sliccy Browser and Sliccy
        /// comes below it; every app stays reachable, however Macs are named.
        func testSendToMacNamesSliccyBrowserBeforeSliccyOnTheSameMac() {
            func device(_ id: String, _ platform: String, _ name: String) -> SliccySharedDevice {
                .init(id: id, platform: platform, modifiedAt: Date(), name: name, groups: [])
            }
            let devices = [
                device("s1", "mac", "Studio"), device("alone", "mac", "Mini"), device("b1", "mac-browser", "Studio"),
                device("pad", "ios", "Studio"), device("s2", "mac", "Studio"), device("b2", "mac-browser", "Studio"),
            ]

            let receivers = SliccyTabReceiver.all(among: devices)
            XCTAssertEqual(receivers.map(\.id), ["b1", "b2", "s1", "s2", "alone"])
            XCTAssertEqual(
                receivers.map(\.label), ["Studio", "Studio", "SLICC on Studio", "SLICC on Studio", "Mini"])

            // Sliccy Browser on the Mac itself, which doesn't send to itself.
            XCTAssertEqual(
                SliccyTabReceiver.all(among: [device("s", "mac", "Mini")], thisMac: "Mini").map(\.label),
                ["SLICC on Mini"])
        }

        // MARK: - Actions - Fixtures

        private func sentRequest(_ id: String) throws -> CKRecord {
            try SliccySharedTabCodec.requestRecord(
                .init(
                    id: id, targetDevice: Self.pad, sourceDevice: Self.mac, createdAt: Date(),
                    payload: .init(url: "https://example.com/sent", title: "", group: nil, from: "Mac")))
        }

        private func macRecord() throws -> CKRecord {
            try SliccySharedTabCodec.deviceRecord(
                device: Self.mac, platform: "mac", modifiedAt: Date(),
                payload: .init(
                    name: "Mac",
                    groups: [
                        .init(
                            id: "i", name: "seven",
                            tabs: [.init(id: "t", url: "https://e.test/", title: "", active: nil)])
                    ]))
        }

        private func openedCount(_ url: String, in browser: BrowserStore) throws -> Int {
            try XCTUnwrap(browser.shownSpace).tabs.models.filter { $0.url == url }.count
        }

        private func opened(_ url: String, in browser: BrowserStore) throws -> Bool {
            try openedCount(url, in: browser) > 0
        }

        private func makeBrowser(locked: Bool = false, onlyLocked: Bool = false) -> BrowserStore {
            let work = SpaceState.Seed(
                name: "Work",
                tabs: [TabState.Seed(title: "Work", url: URL(string: "https://example.com/work"), placement: .current)])
            let secret = SpaceState.Seed(
                name: "Secret",
                tabs: [
                    TabState.Seed(title: "Secret", url: URL(string: "https://example.com/secret"), placement: .current)
                ],
                accessPolicy: .deviceOwnerAuthentication)
            let spaces = onlyLocked ? [secret] : locked ? [work, secret] : [work]
            return BrowserStore(seed: SessionState.Seed(spaces: spaces), showing: spaces[0].id)
        }
    }

    /// The zone in memory, which counts what was asked of it.
    @MainActor
    private final class SliccyMemoryTabDatabase: SliccySharedTabDatabase {
        var records: [String: CKRecord] = [:]
        var saves: [CKRecord] = []
        var deletes: [CKRecord.ID] = []
        var asked: [Data?] = []
        var failsNextPage = false
        var expiresTokenOnce = false
        var failsDeletes = false
        /// Runs while a fetch is suspended, as another task would.
        var whileFetching: (() async -> Void)?

        func changes(since token: Data?) async throws -> SliccySharedTabChanges {
            asked.append(token)
            if let whileFetching {
                self.whileFetching = nil
                await whileFetching()
            }
            if failsNextPage {
                failsNextPage = false
                throw CKError(.networkFailure)
            }
            if expiresTokenOnce, token != nil {
                expiresTokenOnce = false
                throw CKError(.changeTokenExpired)
            }
            return SliccySharedTabChanges(
                records: token == nil ? Array(records.values) : [], deletions: [], token: Data("page".utf8),
                moreComing: false)
        }

        func save(_ record: CKRecord) async throws {
            saves.append(record)
            records[record.recordID.recordName] = record
        }

        func delete(_ recordID: CKRecord.ID) async throws {
            if failsDeletes { throw CKError(.networkUnavailable) }
            deletes.append(recordID)
            records[recordID.recordName] = nil
        }
    }
#endif
