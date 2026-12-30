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

/// Permission bits a page asks for, which must be ones a file can have.
struct BrowserFolderMode: Sendable {
    // MARK: - Variables

    let value: mode_t

    // MARK: - Initializers

    init(_ bits: Int) throws(BrowserFolderFailure) {
        guard (0...0o7777).contains(bits) else { throw .invalid }
        value = mode_t(bits)
    }
}

/// `{op: "stat", path}`: the attr of the path itself, a link included.
struct BrowserFolderStat: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        try folder.at(BrowserFolderPath(path)) { (directory, name) throws(BrowserFolderFailure) in
            try BrowserFolderAttr(at: directory, name: name, keys: folder.keys)
        }
    }
}

/// `{op: "list", path}`: each entry of a folder with its attr. One that
/// vanishes meanwhile is left out.
struct BrowserFolderList: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let listed = try folder.at(BrowserFolderPath(path)) { (directory, name) throws(BrowserFolderFailure) in
            let opened = openat(directory, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard opened >= 0 else { throw .last }
            return opened
        }
        guard let stream = fdopendir(listed) else {
            let failure = BrowserFolderFailure.last
            Darwin.close(listed)
            throw failure
        }
        defer { closedir(stream) }
        var entries: [BrowserFolderAnswer.Entry] = []
        while let entry = readdir(stream) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { bytes in
                String(decoding: bytes.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
            }
            guard name != ".", name != "..",
                let attr = try? BrowserFolderAttr(at: listed, name: name, keys: folder.keys)
            else { continue }
            entries.append(BrowserFolderAnswer.Entry(name: name, attr: attr))
        }
        return BrowserFolderAnswer.Listing(entries: entries)
    }
}

/// `{op: "mkdir", path, mode?, parent?}`: one new folder, not its parents.
/// With `parent`, the key `stat` or `list` gave the folder it goes in, it is
/// made in that folder or not at all: the key is checked on the folder the
/// walk opened, and the folder is made on that same descriptor, so a folder
/// moved or swapped for a link meanwhile answers `ESTALE` and nothing is made.
struct BrowserFolderMakeDirectory: BrowserFolderOperation {
    let path: String
    let mode: Int?
    let parent: String?

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        guard !path.isRoot else { throw BrowserFolderFailure(errno: EEXIST) }
        let mode = try BrowserFolderMode(mode ?? 0o777)
        let parent = parent
        try folder.at(path, failingWalkAs: parent.map { _ in .staleParent }) {
            (directory, name) throws(BrowserFolderFailure) in
            if let parent, try folder.keys.key(ofOpen: directory) != parent { throw .staleParent }
            guard mkdirat(directory, name, mode.value) == 0 else { throw .last }
        }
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
        try folder.at(path) { (directory, name) throws(BrowserFolderFailure) in
            guard unlinkat(directory, name, AT_REMOVEDIR) == 0 else { throw .last }
        }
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
        try folder.at(path) { (directory, name) throws(BrowserFolderFailure) in
            guard try !BrowserFolderAttr(at: directory, name: name).isDirectory else {
                throw BrowserFolderFailure(errno: EISDIR)
            }
            guard unlinkat(directory, name, 0) == 0 else { throw .last }
        }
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
        try folder.at(source) { (sourceDirectory, sourceName) throws(BrowserFolderFailure) in
            try folder.at(destination) { (destinationDirectory, destinationName) throws(BrowserFolderFailure) in
                guard renameat(sourceDirectory, sourceName, destinationDirectory, destinationName) == 0 else {
                    throw .last
                }
            }
        }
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
        try folder.at(path) { (directory, name) throws(BrowserFolderFailure) in
            guard symlinkat(target, directory, name) == 0 else { throw .last }
        }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }
}

/// `{op: "readlink", path}`: what a link holds.
struct BrowserFolderReadLink: BrowserFolderOperation {
    let path: String

    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        try folder.at(BrowserFolderPath(path)) { (directory, name) throws(BrowserFolderFailure) in
            var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX) + 1)
            let count = buffer.withUnsafeMutableBufferPointer { readlinkat(directory, name, $0.baseAddress!, $0.count) }
            guard count >= 0 else { throw .last }
            return BrowserFolderAnswer.Link(target: String(decoding: buffer.prefix(count), as: UTF8.self))
        }
    }
}

/// `{op: "setattr", path, size?, mode?, mtime?, atime?}`: `size` truncates or
/// extends with zeros, then `mode` and the times, in milliseconds, apply.
/// `size` on a folder is `EISDIR`, and `size` or `mode` on a link `EINVAL`.
/// A value no file can hold is `EINVAL` too.
struct BrowserFolderSetAttr: BrowserFolderOperation {
    /// The furthest from 1970 a time may lie, in seconds: about 285 years
    /// either way, inside the 64-bit nanoseconds APFS keeps, so a time that
    /// is set reads back as it was.
    private static let mostSeconds = 9_000_000_000.0

    let path: String
    let size: Int64?
    let mode: Int?
    let mtime: Double?
    let atime: Double?

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        let mode = try mode.map { (mode) throws(BrowserFolderFailure) in try BrowserFolderMode(mode) }
        let times = try [atime, mtime].map { (time) throws(BrowserFolderFailure) in try Self.time(time) }
        if let size, size < 0 { throw .invalid }
        try folder.at(path) { (directory, name) throws(BrowserFolderFailure) in
            let attr = try BrowserFolderAttr(at: directory, name: name)
            if size != nil || mode != nil, attr.isSymlink { throw BrowserFolderFailure(errno: EINVAL) }
            if let size {
                guard !attr.isDirectory else { throw BrowserFolderFailure(errno: EISDIR) }
                let file = openat(directory, name, O_WRONLY | O_NOFOLLOW | O_CLOEXEC)
                guard file >= 0 else { throw .last }
                defer { Darwin.close(file) }
                guard ftruncate(file, off_t(size)) == 0 else { throw .last }
            }
            if let mode, fchmodat(directory, name, mode.value, AT_SYMLINK_NOFOLLOW) != 0 { throw .last }
            if mtime != nil || atime != nil {
                guard utimensat(directory, name, times, AT_SYMLINK_NOFOLLOW) == 0 else { throw .last }
            }
        }
        folder.changes.changed([path])
        return BrowserFolderAnswer.Empty()
    }

    private static func time(_ milliseconds: Double?) throws(BrowserFolderFailure) -> timespec {
        guard let milliseconds else { return timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)) }
        let seconds = (milliseconds / 1000).rounded(.down)
        guard seconds.isFinite, abs(seconds) <= mostSeconds else { throw .invalid }
        let nanoseconds = min(((milliseconds - seconds * 1000) * 1_000_000).rounded(), 999_999_999)
        return timespec(tv_sec: Int(seconds), tv_nsec: Int(max(nanoseconds, 0)))
    }
}

/// `{op: "statfs"}`: the size and free space of the folder's volume.
struct BrowserFolderStatfs: BrowserFolderOperation {
    var writes: Bool { false }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        var space = statfs()
        guard fstatfs(folder.root, &space) == 0 else { throw .last }
        return BrowserFolderAnswer.Space(
            bsize: UInt64(space.f_bsize), blocks: UInt64(space.f_blocks), bfree: UInt64(space.f_bfree),
            bavail: UInt64(space.f_bavail))
    }
}

/// `{op: "open", path, write?, create?, truncate?, exclusive?, mode?}`: a
/// handle and the file's attr. One opened only to read is a name, which holds
/// nothing open; one opened to write holds the file open, and `create`,
/// `exclusive`, `truncate` and `mode` apply here, as with `open(2)`. A link is
/// `ELOOP`, since the kernel follows links itself. With `parent`, the key
/// `stat` or `list` gave the folder it goes in, only an exclusive create is
/// taken: the key is checked on the folder the walk opened and the file is
/// made on that same descriptor, so a folder moved, replaced or swapped for a
/// link meanwhile answers `ESTALE` and nothing is made.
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
    let parent: String?

    var writes: Bool { [write, create, truncate, exclusive].contains(true) || parent != nil }

    func perform(on folder: isolated BrowserFolderConnection) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        let path = try BrowserFolderPath(path)
        if parent != nil, create != true || exclusive != true || truncate == true { throw .invalid }
        guard writes else {
            let attr = try folder.at(path) { (directory, name) throws(BrowserFolderFailure) in
                try BrowserFolderAttr(at: directory, name: name)
            }
            guard !attr.isSymlink else { throw BrowserFolderFailure(errno: ELOOP) }
            guard !attr.isDirectory else { throw BrowserFolderFailure(errno: EISDIR) }
            return BrowserFolderAnswer.Opened(fh: try folder.keep(path, descriptor: nil), attr: attr)
        }
        let mode = try BrowserFolderMode(mode ?? owner?.mode ?? 0o666)
        var flags = O_NOFOLLOW | O_CLOEXEC | (write == true ? O_RDWR : O_RDONLY)
        if create == true { flags |= O_CREAT }
        if exclusive == true { flags |= O_EXCL }
        if truncate == true { flags |= O_TRUNC }
        let parent = parent
        let descriptor = try folder.at(path, failingWalkAs: parent.map { _ in .staleParent }) {
            (directory, name) throws(BrowserFolderFailure) in
            if let parent, try folder.keys.key(ofOpen: directory) != parent { throw .staleParent }
            let descriptor = openat(directory, name, flags, mode.value)
            guard descriptor >= 0 else { throw .last }
            return descriptor
        }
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
