import Darwin
import Foundation

/// How a folder call fails, as the hostfs protocol names it: the POSIX error
/// name a page's promise rejects with, as `code`, and a message that never
/// names a path on this device.
struct BrowserFolderFailure: Error, Equatable, Sendable {
    // MARK: - Static Variables

    /// The names the protocol uses for the errors the file system raises.
    private static let names: [Int32: String] = [
        EPERM: "EPERM", ENOENT: "ENOENT", EIO: "EIO", EBADF: "EBADF", EACCES: "EACCES", EBUSY: "EBUSY",
        EEXIST: "EEXIST", EXDEV: "EXDEV", ENOTDIR: "ENOTDIR", EISDIR: "EISDIR", EINVAL: "EINVAL",
        EMFILE: "EMFILE", ENFILE: "ENFILE", EFBIG: "EFBIG", ENOSPC: "ENOSPC", EROFS: "EROFS",
        EMLINK: "EMLINK", ELOOP: "ELOOP", ENAMETOOLONG: "ENAMETOOLONG", ENOTEMPTY: "ENOTEMPTY",
        EDQUOT: "EDQUOT", ENOTSUP: "ENOTSUP", EAGAIN: "EAGAIN", ETIMEDOUT: "ETIMEDOUT", ESTALE: "ESTALE",
        EINTR: "EINTR",
    ]

    static let readOnly = Self(code: "EROFS", message: "the folder is read-only")
    static let invalid = Self(code: "EINVAL", message: "the call is not one Crest answers")
    /// Refused for good: the page isn't one that may use folders, so a page
    /// drops the mount.
    static let denied = Self(code: "EACCES", message: "this page may not use folders")
    /// Refused for good: no grant of this page's names the folder.
    static let unknownFolder = Self(code: "ENOENT", message: "Crest does not know this folder")
    /// Refused for now, as while the page's Space is locked: the kernel
    /// tries again and keeps the mount.
    static let unavailable = Self(code: "ENOTCONN", message: "this page can't use folders right now")
    /// The granted folder can't be opened now, as while its volume is away:
    /// the kernel tries again and keeps the mount.
    static let unreachable = Self(code: "EIO", message: "the folder can't be reached right now")
    static let gone = Self(code: "ENOTCONN", message: "the folder's connection is closed")
    static let outside = Self(code: "EACCES", message: "the path leaves the folder")
    static let root = Self(code: "EBUSY", message: "the folder itself can't be changed")
    static let badHandle = Self(code: "EBADF", message: "no such open file")
    static let tooManyHandles = Self(code: "EMFILE", message: "too many open files")
    static let stale = Self(code: "ESTALE", message: "the file changed while it was being read")
    static let staleParent = Self(code: "ESTALE", message: "the parent folder changed since it was looked up")

    // MARK: - Variables

    let code: String
    let message: String

    /// What a page's promise rejects with.
    var answer: [String: String] { ["code": code, "message": message] }

    // MARK: - Initializers

    init(code: String, message: String) {
        self.code = code
        self.message = message
    }

    /// The failure `errno` names, with the system's description of it.
    init(errno number: Int32) {
        self.init(code: Self.names[number] ?? "EIO", message: String(cString: strerror(number)))
    }

    /// The failure the last system call left in `errno`.
    static var last: Self { Self(errno: errno) }
}
