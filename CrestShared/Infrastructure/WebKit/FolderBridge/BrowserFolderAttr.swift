import Darwin
import Foundation

/// What the hostfs protocol says about a file, a folder or a link: its kind,
/// size, modification time in milliseconds, permission bits, inode, and an
/// etag that changes whenever its contents might have.
struct BrowserFolderAttr: Encodable, Equatable, Sendable {
    // MARK: - Variables

    let kind: String
    let size: Int64
    let mtime: Double
    let mode: Int
    let ino: UInt64
    let etag: String

    var isDirectory: Bool { kind == "directory" }
    var isSymlink: Bool { kind == "symlink" }

    // MARK: - Initializers

    init(_ status: stat) {
        switch status.st_mode & S_IFMT {
        case S_IFDIR: kind = "directory"
        case S_IFLNK: kind = "symlink"
        case S_IFIFO: kind = "fifo"
        default: kind = "file"
        }
        size = Int64(status.st_size)
        // Seconds and nanoseconds stay apart: a file stamped past 2262, by
        // a page or another app, holds more nanoseconds than 64 bits do.
        let seconds = status.st_mtimespec.tv_sec
        let nanoseconds = status.st_mtimespec.tv_nsec
        mtime = Double(seconds) * 1000 + Double(nanoseconds) / 1_000_000
        mode = Int(status.st_mode & 0o7777)
        ino = UInt64(status.st_ino)
        etag = "\(size)-\(seconds).\(nanoseconds)-\(ino)"
    }

    /// What `fstatat` says about `name` in the folder `directory`: a link
    /// itself, never what it names.
    init(at directory: Int32, name: String) throws(BrowserFolderFailure) {
        var status = stat()
        guard fstatat(directory, name, &status, AT_SYMLINK_NOFOLLOW) == 0 else { throw .last }
        self.init(status)
    }

    /// What `fstat` says about the open file `descriptor`.
    init(descriptor: Int32) throws(BrowserFolderFailure) {
        var status = stat()
        guard fstat(descriptor, &status) == 0 else { throw .last }
        self.init(status)
    }
}
