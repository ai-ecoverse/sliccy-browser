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
        let nanoseconds = Int64(status.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(status.st_mtimespec.tv_nsec)
        mtime = Double(nanoseconds) / 1_000_000
        mode = Int(status.st_mode & 0o7777)
        ino = UInt64(status.st_ino)
        etag = "\(size)-\(nanoseconds)-\(ino)"
    }

    /// What `lstat` says about `path`: the link itself, never what it names.
    init(linkAt path: String) throws(BrowserFolderFailure) {
        var status = stat()
        guard lstat(path, &status) == 0 else { throw .last }
        self.init(status)
    }

    /// What `fstat` says about the open file `descriptor`.
    init(descriptor: Int32) throws(BrowserFolderFailure) {
        var status = stat()
        guard fstat(descriptor, &status) == 0 else { throw .last }
        self.init(status)
    }
}
