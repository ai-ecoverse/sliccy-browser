import Darwin
import Foundation

/// One hostfs call a page makes on a folder, `{op, …}`, decoded from what it
/// posted. Each kind answers itself, with the answer the protocol gives it.
protocol BrowserFolderOperation: Decodable, Sendable {
    /// Whether it changes the folder, which a read-only connection refuses.
    var writes: Bool { get }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable
}

extension BrowserFolderOperation {
    // MARK: - Variables

    var writes: Bool { true }
}

/// The answers calls give that aren't an attr.
enum BrowserFolderAnswer {
    struct Empty: Encodable, Sendable {}

    struct Opened: Encodable, Sendable {
        let fh: Int
        let attr: BrowserFolderAttr
    }

    struct Released: Encodable, Sendable {
        let attr: BrowserFolderAttr?
    }

    struct Entry: Encodable, Sendable {
        let name: String
        let attr: BrowserFolderAttr
    }

    struct Listing: Encodable, Sendable {
        let entries: [Entry]
    }

    struct Link: Encodable, Sendable {
        let target: String
    }

    struct Space: Encodable, Sendable {
        let bsize: UInt64
        let blocks: UInt64
        let bfree: UInt64
        let bavail: UInt64
    }
}

/// `{op: "stat", path}`: the attr of the path itself, a link included.
struct BrowserFolderStat: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        try BrowserFolderAttr(linkAt: folder.full(BrowserFolderPath(path)))
    }
}

/// `{op: "list", path}`: each entry of a folder with its attr. One that
/// vanishes meanwhile is left out.
struct BrowserFolderList: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let full = try folder.full(BrowserFolderPath(path))
        guard try BrowserFolderAttr(linkAt: full).isDirectory else { throw BrowserFolderFailure(errno: ENOTDIR) }
        guard let directory = opendir(full) else { throw .last }
        defer { closedir(directory) }
        var entries: [BrowserFolderAnswer.Entry] = []
        while let entry = readdir(directory) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { bytes in
                String(decoding: bytes.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
            }
            guard name != ".", name != "..", let attr = try? BrowserFolderAttr(linkAt: full + "/" + name) else {
                continue
            }
            entries.append(BrowserFolderAnswer.Entry(name: name, attr: attr))
        }
        return BrowserFolderAnswer.Listing(entries: entries)
    }
}

/// `{op: "mkdir", path, mode?}`: one new folder, not its parents.
struct BrowserFolderMakeDirectory: BrowserFolderOperation {
    let path: String
    let mode: Int?

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        guard !path.isRoot else { throw BrowserFolderFailure(errno: EEXIST) }
        guard mkdir(try folder.full(path), mode_t(mode ?? 0o777)) == 0 else { throw .last }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "rmdir", path}`: removes an empty folder.
struct BrowserFolderRemoveDirectory: BrowserFolderOperation {
    let path: String

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        guard !path.isRoot else { throw .root }
        guard rmdir(try folder.full(path)) == 0 else { throw .last }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "unlink", path}`: removes a file or a link, never a folder.
struct BrowserFolderUnlink: BrowserFolderOperation {
    let path: String

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        guard !path.isRoot else { throw .root }
        let full = try folder.full(path)
        guard try !BrowserFolderAttr(linkAt: full).isDirectory else { throw BrowserFolderFailure(errno: EISDIR) }
        guard unlink(full) == 0 else { throw .last }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "rename", from, to}`, as `rename(2)`.
struct BrowserFolderRename: BrowserFolderOperation {
    let from: String
    let to: String

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let source = try BrowserFolderPath(from)
        let destination = try BrowserFolderPath(to)
        guard !source.isRoot, !destination.isRoot else { throw .root }
        guard rename(try folder.full(source), try folder.full(destination)) == 0 else { throw .last }
        folder.changes.changed([source, destination])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "symlink", target, path}`: a link holding `target` as given.
struct BrowserFolderSymlink: BrowserFolderOperation {
    let target: String
    let path: String

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        guard !target.contains("\0") else { throw .invalid }
        guard !path.isRoot else { throw BrowserFolderFailure(errno: EEXIST) }
        guard symlink(target, try folder.full(path)) == 0 else { throw .last }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "readlink", path}`: what a link holds.
struct BrowserFolderReadLink: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let full = try folder.full(BrowserFolderPath(path))
        var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX) + 1)
        let count = buffer.withUnsafeMutableBufferPointer { readlink(full, $0.baseAddress!, $0.count) }
        guard count >= 0 else { throw .last }
        return BrowserFolderAnswer.Link(target: String(decoding: buffer.prefix(count), as: UTF8.self))
    }
}

/// `{op: "setattr", path, size?, mode?, mtime?, atime?}`: `size` truncates or
/// extends with zeros, then `mode` and the times, in milliseconds, apply.
/// `size` on a folder is `EISDIR`, and `size` or `mode` on a link `EINVAL`.
struct BrowserFolderSetAttr: BrowserFolderOperation {
    let path: String
    let size: Int64?
    let mode: Int?
    let mtime: Double?
    let atime: Double?

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        let full = try folder.full(path)
        let attr = try BrowserFolderAttr(linkAt: full)
        if size != nil || mode != nil, attr.isSymlink { throw BrowserFolderFailure(errno: EINVAL) }
        if let size {
            guard !attr.isDirectory else { throw BrowserFolderFailure(errno: EISDIR) }
            guard size >= 0 else { throw BrowserFolderFailure.invalid }
            guard truncate(full, off_t(size)) == 0 else { throw BrowserFolderFailure.last }
        }
        if let mode, chmod(full, mode_t(mode & 0o7777)) != 0 { throw .last }
        if mtime != nil || atime != nil {
            let times = [Self.time(atime), Self.time(mtime)]
            guard utimensat(AT_FDCWD, full, times, AT_SYMLINK_NOFOLLOW) == 0 else { throw .last }
        }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }

    private static func time(_ milliseconds: Double?) -> timespec {
        guard let milliseconds else { return timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)) }
        let nanoseconds = Int64((milliseconds * 1_000_000).rounded())
        return timespec(tv_sec: Int(nanoseconds / 1_000_000_000), tv_nsec: Int(nanoseconds % 1_000_000_000))
    }
}

/// `{op: "statfs"}`: the size and free space of the folder's volume.
struct BrowserFolderStatfs: BrowserFolderOperation {
    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        var space = statfs()
        guard statfs(folder.root, &space) == 0 else { throw .last }
        return BrowserFolderAnswer.Space(
            bsize: UInt64(space.f_bsize), blocks: UInt64(space.f_blocks), bfree: UInt64(space.f_bfree),
            bavail: UInt64(space.f_bavail))
    }
}

/// `{op: "open", path, write?, create?, truncate?, exclusive?, mode?}`: a
/// handle and the file's attr. One opened only to read is a name, which holds
/// nothing open; one opened to write holds the file open, and `create`,
/// `exclusive`, `truncate` and `mode` apply here, as with `open(2)`. A link is
/// `ELOOP`, since the kernel follows links itself.
struct BrowserFolderOpen: BrowserFolderOperation {
    struct Owner: Decodable, Sendable {
        let mode: Int?
    }

    let path: String
    let write: Bool?
    let create: Bool?
    let truncate: Bool?
    let exclusive: Bool?
    let mode: Int?
    let owner: Owner?

    var writes: Bool { [write, create, truncate, exclusive].contains(true) }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        let full = try folder.full(path)
        guard writes else {
            let attr = try BrowserFolderAttr(linkAt: full)
            guard !attr.isSymlink else { throw BrowserFolderFailure(errno: ELOOP) }
            guard !attr.isDirectory else { throw BrowserFolderFailure(errno: EISDIR) }
            return BrowserFolderAnswer.Opened(fh: try folder.keep(path, descriptor: nil), attr: attr)
        }
        var flags = O_NOFOLLOW | O_CLOEXEC | (write == true ? O_RDWR : O_RDONLY)
        if create == true { flags |= O_CREAT }
        if exclusive == true { flags |= O_EXCL }
        if truncate == true { flags |= O_TRUNC }
        let descriptor = Darwin.open(full, flags, mode_t((mode ?? owner?.mode ?? 0o666) & 0o7777))
        guard descriptor >= 0 else { throw .last }
        let attr: BrowserFolderAttr
        do {
            attr = try BrowserFolderAttr(descriptor: descriptor)
        } catch {
            Darwin.close(descriptor)
            throw error
        }
        if create == true || truncate == true { folder.changes.changed([path]) }
        return BrowserFolderAnswer.Opened(fh: try folder.keep(path, descriptor: descriptor), attr: attr)
    }
}

/// `{op: "release", fh}`: closes a handle, with the file's attr when it was
/// opened to write.
struct BrowserFolderRelease: BrowserFolderOperation {
    let fh: Int

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        BrowserFolderAnswer.Released(attr: try folder.release(fh))
    }
}
