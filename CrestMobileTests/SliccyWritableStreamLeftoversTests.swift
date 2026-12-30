#if SLICCY
    import XCTest

    @testable import CrestMobile

    /// Sliccy Browser deletes the files WebKit left in earlier launches, and
    /// never one a stream of this launch writes.
    final class SliccyWritableStreamLeftoversTests: XCTestCase {
        func testOnlyFilesListedAtLaunchAreDeleted() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            XCTAssertEqual(SliccyWritableStreamLeftovers(in: folder).remove(), .init(), "a missing folder is no error")

            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            func write(_ name: String, _ text: String) throws {
                try Data(text.utf8).write(to: folder.appendingPathComponent(name))
            }
            try write("FileSystemWritableStreamOld", "12345")
            try write("FileSystemWritableStreamReused", "old")
            try write("BlobRegistryFile", "other")

            let leftovers = SliccyWritableStreamLeftovers(in: folder)
            try write("FileSystemWritableStreamNew", "new")
            try FileManager.default.removeItem(at: folder.appendingPathComponent("FileSystemWritableStreamReused"))
            try write("FileSystemWritableStreamReused", "new")

            XCTAssertEqual(leftovers.remove(), .init(count: 1, bytes: 5))
            XCTAssertEqual(
                Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)),
                ["BlobRegistryFile", "FileSystemWritableStreamNew", "FileSystemWritableStreamReused"])
        }
    }
#endif
