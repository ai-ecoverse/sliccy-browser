import Foundation
import SQLite3

@testable import Crest

/// The library the core keeps in a storage directory, read as the next launch
/// would read it: the rows of its files, put back into the session and the
/// journal they make.
struct BrowserStoredLibrary {
    // MARK: - Types

    /// The files of the library.
    enum File: String, CaseIterable {
        case spaces, history, archive, device

        /// The files that hold the session and the journal.
        static let session: [File] = [.spaces, .history, .archive]
    }

    private struct Row {
        let kind: String
        let space: String
        let key: String
        let uploads: Bool
        let data: Data
    }

    enum LibraryError: Error {
        case sqlite(Int32)
        case malformed(String)
    }

    // MARK: - Static Variables

    /// The rows of each list a Space's own document holds, by its member.
    private static let lists = [
        "folder": "folders", "tab": "tabs", "split": "splitGroups", "archived_tab": "archivedTabs",
    ]

    // MARK: - Variables

    let directory: URL

    /// The folder the core keeps the library in.
    var folder: URL { directory.appendingPathComponent("Library", isDirectory: true) }

    /// What asks the cloud transport to start over from a full pull.
    var cloudRecovery: URL { folder.appendingPathComponent("cloud-recovery") }

    func url(of file: File) -> URL { folder.appendingPathComponent(file.rawValue + ".sqlite") }

    // MARK: - Actions - Reading

    /// The session without history, and each Space's history, in the form an
    /// installed release kept them.
    func session() throws -> (core: Data, history: [LegacyHistory]) {
        let rows = try rows()
        guard var core = try rows.first(where: { $0.kind == "session" }).map(Self.document) else {
            throw LibraryError.malformed("session")
        }
        var history: [LegacyHistory] = []
        core["spaces"] = try rows.filter { $0.kind == "space" }.map { row in
            var space = try Self.document(row)
            for (kind, member) in Self.lists {
                space[member] = try rows.filter { $0.kind == kind && $0.space == row.key }.map(Self.document)
            }
            guard let id = UUID(uuidString: row.key) else { throw LibraryError.malformed("space") }
            let visits = try rows.filter { $0.kind == "visit" && $0.space == row.key }.map(Self.document)
            history.append(LegacyHistory(spaceID: id, entries: try JSONSerialization.data(withJSONObject: visits)))
            return space
        }
        return (try JSONSerialization.data(withJSONObject: core), history)
    }

    /// The sync journal: every record the core accepted, in whichever file
    /// holds what it describes, under the highest clock any of them holds.
    func journal() throws -> Data? {
        let rows = try rows()
        guard var journal = try rows.first(where: { $0.kind == "journal" }).map(Self.document) else { return nil }
        let records = try rows.filter { $0.kind == "record" }.map {
            (document: try Self.document($0), uploads: $0.uploads)
        }
        journal["logicalClock"] =
            rows.filter { $0.kind == "clock" }.compactMap { UInt64(String(decoding: $0.data, as: UTF8.self)) }.max()
            ?? 0
        journal["records"] = records.map(\.document)
        journal["pendingRecordIDs"] = records.filter(\.uploads).compactMap { $0.document["id"] }
        return try JSONSerialization.data(withJSONObject: journal)
    }

    private static func document(_ row: Row) throws -> [String: Any] {
        guard let document = try JSONSerialization.jsonObject(with: row.data) as? [String: Any] else {
            throw LibraryError.malformed(row.kind)
        }
        return document
    }

    /// Every row of the session's files, each list in its order.
    private func rows() throws -> [Row] {
        try File.session.flatMap { file in
            try withConnection(to: file) { connection in
                var rows: [Row] = []
                try Self.query(
                    "SELECT kind, space, key, uploads, data FROM library_entry ORDER BY kind, space, place, key",
                    in: connection
                ) { statement in
                    let bytes = sqlite3_column_blob(statement, 4)
                    rows.append(
                        Row(
                            kind: Self.text(statement, 0), space: Self.text(statement, 1), key: Self.text(statement, 2),
                            uploads: sqlite3_column_int64(statement, 3) != 0,
                            data: bytes.map { Data(bytes: $0, count: Int(sqlite3_column_bytes(statement, 4))) }
                                ?? Data()))
                }
                return rows
            }
        }
    }

    /// The Space this device's records say `window` shows, or nil when they
    /// keep nothing of that window.
    func shownSpace(of window: UUID) throws -> UUID? {
        try withConnection(to: .device) { connection in
            var shown: UUID?
            try Self.query("SELECT id, shown_space FROM device_window", in: connection) { statement in
                if UUID(uuidString: Self.text(statement, 0)) == window {
                    shown = UUID(uuidString: Self.text(statement, 1))
                }
            }
            return shown
        }
    }

    // MARK: - Actions - Copying

    /// Copies the storage directory as it stands now into `copy`, a new
    /// directory, as a process that stopped now would leave it.
    func copy(to copy: URL) throws {
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: folder, to: BrowserStoredLibrary(directory: copy).folder)
    }

    // MARK: - Actions - SQLite

    /// Opens `file` to read it. The core closes a file it is not writing, which
    /// takes its write-ahead log away, and macOS lets only a connection that
    /// may write bring the log back, so one that may only read finds nothing.
    private func withConnection<T>(to file: File, _ body: (OpaquePointer) throws -> T) throws -> T {
        var connection: OpaquePointer?
        let opened = sqlite3_open_v2(url(of: file).path, &connection, SQLITE_OPEN_READWRITE, nil)
        guard opened == SQLITE_OK, let connection else {
            if let connection { sqlite3_close(connection) }
            throw LibraryError.sqlite(opened)
        }
        defer { sqlite3_close(connection) }
        sqlite3_busy_timeout(connection, 2000)
        return try body(connection)
    }

    private static func query(_ sql: String, in connection: OpaquePointer, row: (OpaquePointer) -> Void) throws {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(connection, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else { throw LibraryError.sqlite(prepared) }
        defer { sqlite3_finalize(statement) }
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw LibraryError.sqlite(result) }
            row(statement)
        }
    }

    private static func text(_ statement: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
    }
}
