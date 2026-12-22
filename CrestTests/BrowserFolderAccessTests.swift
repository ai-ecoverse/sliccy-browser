import XCTest

@testable import Crest

/// A folder a person hands a page reaches only that page's origin in that
/// Space, and a page never reaches past the folder: not by climbing out, not
/// through a link inside it, and not by writing through a read-only grant.
/// A value no file can hold is refused, not trapped on, and a checked `mkdir`
/// or exclusive create is made only in the folder its parent key names.
@MainActor
final class BrowserFolderAccessTests: XCTestCase {
    private var root: URL!
    private var outside: URL!
    private var grantsFile: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("BrowserFolderAccessTests-\(UUID())")
        root = base.appendingPathComponent("folder")
        outside = base.appendingPathComponent("outside")
        grantsFile = base.appendingPathComponent("grants.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("secret".utf8).write(to: outside.appendingPathComponent("secret.txt"))
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("escape"), withDestinationURL: outside)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
        try super.tearDownWithError()
    }

    func testAGrantReachesOnlyItsOwnOriginInItsOwnSpace() throws {
        let seven = "https://www.sliccy.ai"
        let profileID = UUID()
        let grants = BrowserFolderGrants(file: grantsFile)
        let grant = try grants.grant(root, profileID: profileID, origin: seven)

        XCTAssertEqual(
            try grants.url(of: grant.source, profileID: profileID, origin: seven).standardizedFileURL.path,
            root.standardizedFileURL.path)
        XCTAssertThrowsError(try grants.url(of: grant.source, profileID: UUID(), origin: seven))
        XCTAssertThrowsError(try grants.url(of: grant.source, profileID: profileID, origin: "https://evil.example"))

        grants.forget(grant.source, profileID: profileID, origin: "https://evil.example")
        let relaunched = BrowserFolderGrants(file: grantsFile)
        XCTAssertNoThrow(try relaunched.url(of: grant.source, profileID: profileID, origin: seven))

        relaunched.forget(grant.source, profileID: profileID, origin: seven)
        let forgotten = BrowserFolderGrants(file: grantsFile)
        XCTAssertThrowsError(try forgotten.url(of: grant.source, profileID: profileID, origin: seven))
    }

    func testAPageNeverReachesPastItsFolder() async throws {
        let connection = try BrowserFolderConnection(url: root, readonly: false)
        defer { Task { await connection.close() } }

        await assertRefused(connection, BrowserFolderStat(path: "../outside/secret.txt"), with: "EACCES")
        await assertRefused(connection, BrowserFolderStat(path: "/etc/hosts"), with: "EACCES")
        await assertRefused(connection, BrowserFolderStat(path: "escape/secret.txt"), with: "ELOOP")
        await assertRefused(
            connection,
            BrowserFolderOpen(
                path: "escape/new.txt", write: true, create: true, truncate: nil, exclusive: nil, mode: nil, owner: nil,
                parent: nil),
            with: "ELOOP")
        await assertRefused(
            connection,
            BrowserFolderOpen(
                path: "escape", write: nil, create: nil, truncate: nil, exclusive: nil, mode: nil, owner: nil,
                parent: nil),
            with: "ELOOP")
        await assertRefused(connection, BrowserFolderRemoveDirectory(path: ""), with: "EBUSY")
        for mtime in [1e13, 1e20, -1e13, Double.infinity] {
            await assertRefused(
                connection, BrowserFolderSetAttr(path: "", size: nil, mode: nil, mtime: mtime, atime: nil),
                with: "EINVAL")
        }
        for mtime in [8.9e12, -1500.25] {
            _ = try await connection.perform(
                BrowserFolderSetAttr(path: "", size: nil, mode: nil, mtime: mtime, atime: nil))
            let attr = try await connection.perform(BrowserFolderStat(path: ""))
            XCTAssertEqual((attr as? BrowserFolderAttr)?.mtime, mtime)
        }
        await assertRefused(connection, BrowserFolderMakeDirectory(path: "made", mode: -1, parent: nil), with: "EINVAL")
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.appendingPathComponent("new.txt").path))
    }

    func testAReadOnlyConnectionChangesNothing() async throws {
        let connection = try BrowserFolderConnection(url: root, readonly: true)
        defer { Task { await connection.close() } }

        await assertRefused(connection, BrowserFolderMakeDirectory(path: "made", mode: nil, parent: nil), with: "EROFS")
        await assertRefused(
            connection,
            BrowserFolderOpen(
                path: "new.txt", write: true, create: true, truncate: nil, exclusive: nil, mode: nil, owner: nil,
                parent: nil),
            with: "EROFS")
        await assertRefused(connection, BrowserFolderUnlink(path: "escape"), with: "EROFS")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("made").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("new.txt").path))
    }

    func testACheckedMkdirMakesTheFolderOnlyInTheParentItNames() async throws {
        let connection = try BrowserFolderConnection(url: root, readonly: false)
        defer { Task { await connection.close() } }
        let sub = root.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: false)
        let stat = try await connection.perform(BrowserFolderStat(path: "sub"))
        let key = try XCTUnwrap((stat as? BrowserFolderAttr)?.directoryKey)

        _ = try await connection.perform(BrowserFolderMakeDirectory(path: "sub/made", mode: nil, parent: key))
        XCTAssertTrue(FileManager.default.fileExists(atPath: sub.appendingPathComponent("made").path))

        // The folder moved and another took its name: the old key names neither.
        try FileManager.default.moveItem(at: sub, to: root.appendingPathComponent("moved"))
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: false)
        await assertRefused(
            connection, BrowserFolderMakeDirectory(path: "sub/stale", mode: nil, parent: key), with: "ESTALE")
        XCTAssertFalse(FileManager.default.fileExists(atPath: sub.appendingPathComponent("stale").path))

        // The folder became a link out of the mounted folder.
        try FileManager.default.removeItem(at: sub)
        try FileManager.default.createSymbolicLink(at: sub, withDestinationURL: outside)
        await assertRefused(
            connection, BrowserFolderMakeDirectory(path: "sub/escaped", mode: nil, parent: key), with: "ESTALE")
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.appendingPathComponent("escaped").path))
    }

    func testACheckedCreateMakesTheFileOnlyInTheParentItNames() async throws {
        let connection = try BrowserFolderConnection(url: root, readonly: false)
        defer { Task { await connection.close() } }
        let sub = root.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: false)
        let stat = try await connection.perform(BrowserFolderStat(path: "sub"))
        let key = try XCTUnwrap((stat as? BrowserFolderAttr)?.directoryKey)
        func create(_ name: String, exclusive: Bool? = true) -> BrowserFolderOpen {
            BrowserFolderOpen(
                path: "sub/\(name)", write: true, create: true, truncate: false, exclusive: exclusive, mode: 0o644,
                owner: nil, parent: key)
        }

        let made = try await connection.perform(create("made"))
        if let fh = (made as? BrowserFolderAnswer.Opened)?.fh {
            _ = try await connection.perform(BrowserFolderRelease(fh: fh))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: sub.appendingPathComponent("made").path))

        // A file already there is left as it was.
        try Data("keep".utf8).write(to: sub.appendingPathComponent("kept"))
        await assertRefused(connection, create("kept"), with: "EEXIST")
        XCTAssertEqual(try Data(contentsOf: sub.appendingPathComponent("kept")), Data("keep".utf8))

        // A parent key only ever binds an exclusive create.
        await assertRefused(connection, create("loose", exclusive: nil), with: "EINVAL")
        XCTAssertFalse(FileManager.default.fileExists(atPath: sub.appendingPathComponent("loose").path))

        // The folder moved and another took its name: the old key names neither.
        try FileManager.default.moveItem(at: sub, to: root.appendingPathComponent("moved"))
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: false)
        await assertRefused(connection, create("stale"), with: "ESTALE")
        XCTAssertFalse(FileManager.default.fileExists(atPath: sub.appendingPathComponent("stale").path))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: root.appendingPathComponent("moved/stale").path))

        // The folder became a link out of the mounted folder.
        try FileManager.default.removeItem(at: sub)
        try FileManager.default.createSymbolicLink(at: sub, withDestinationURL: outside)
        await assertRefused(connection, create("escaped"), with: "ESTALE")
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.appendingPathComponent("escaped").path))
    }

    private func assertRefused(
        _ connection: BrowserFolderConnection, _ operation: any BrowserFolderOperation, with code: String,
        line: UInt = #line
    ) async {
        do {
            _ = try await connection.perform(operation)
            XCTFail("\(operation) went through", line: line)
        } catch {
            XCTAssertEqual(error.code, code, line: line)
        }
    }
}
