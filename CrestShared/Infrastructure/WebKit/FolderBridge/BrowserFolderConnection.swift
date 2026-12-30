import Darwin
import Foundation

/// One page's connection to a folder it was granted, which answers the
/// hostfs protocol's calls: it holds the folder's access open, the files the
/// page opened, and the changes its watch hears. Calls take turns, so a call
/// that changes the namespace never runs beside another, and a page can't
/// swap a folder for a link between a check and its use.
actor BrowserFolderConnection {
    // MARK: - Types

    /// An open file: a name that holds nothing open between reads, or a
    /// descriptor for one opened to write.
    private struct Handle {
        let path: BrowserFolderPath
        let descriptor: Int32?
    }

    /// What the folder can do, as the protocol's grant says.
    struct Capabilities: Encodable, Sendable {
        let maxIo: Int
        let symlinks = true
        let chmod = true
        let caseInsensitive: Bool
        let normalization = "nfd-insensitive"
        let ranges = true
        /// A `mkdir` that names its parent's key is made in that folder or
        /// not at all.
        let checkedMkdir = true
        /// An exclusive file create that names its parent's key is made in
        /// that folder or not at all.
        let checkedCreate = true
        let readonly: Bool
    }

    // MARK: - Static Variables

    /// The most bytes one read or write carries. They travel as base64 in a
    /// script message, and each must finish well inside the kernel's 20 s.
    static let maxIo = 1024 * 1024
    private static let mostHandles = 1024

    // MARK: - Variables

    nonisolated let capabilities: Capabilities
    nonisolated let changes: BrowserFolderChanges
    /// The keys this connection gives its folders.
    nonisolated let keys = BrowserFolderKeys()
    /// A descriptor of the folder, which every path is opened from.
    let root: Int32
    let isReadOnly: Bool
    private let url: URL
    private let isScoped: Bool
    private var handles: [Int: Handle] = [:]
    private var nextHandle = 0
    private var isClosed = false

    // MARK: - Initializers

    /// Opens `url`, the folder a grant names, holding its access until the
    /// connection closes.
    init(url: URL, readonly: Bool) throws(BrowserFolderFailure) {
        let isScoped = url.startAccessingSecurityScopedResource()
        guard let real = realpath(url.path(percentEncoded: false), nil) else {
            let failure = BrowserFolderFailure.last
            if isScoped { url.stopAccessingSecurityScopedResource() }
            throw failure
        }
        let rootPath = String(cString: real)
        free(real)
        let root = Darwin.open(rootPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard root >= 0 else {
            let failure = BrowserFolderFailure.last
            if isScoped { url.stopAccessingSecurityScopedResource() }
            throw failure
        }
        let caseSensitive = (try? url.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
            .volumeSupportsCaseSensitiveNames
        self.url = url
        self.isScoped = isScoped
        self.root = root
        isReadOnly = readonly
        capabilities = Capabilities(maxIo: Self.maxIo, caseInsensitive: caseSensitive == false, readonly: readonly)
        changes = BrowserFolderChanges(url: url, root: rootPath)
    }

    // MARK: - Actions - Calls

    /// Answers `operation`, refusing one that changes the folder when the
    /// connection is read-only.
    func perform(_ operation: any BrowserFolderOperation) throws(BrowserFolderFailure) -> any Encodable & Sendable {
        guard !isClosed else { throw .gone }
        if operation.writes, isReadOnly { throw .readOnly }
        return try operation.perform(on: self)
    }

    /// Up to `size` bytes of the file `fh` from `offset`: short at its end,
    /// empty past it. A name handle opens the file again for each read, and
    /// refuses when it no longer has the etag `ifMatch` names, so the kernel
    /// reads it again instead of mixing two versions.
    func read(_ fh: Int, offset: Int64, size: Int, ifMatch: String?) throws(BrowserFolderFailure) -> Data {
        guard !isClosed else { throw .gone }
        guard offset >= 0, size >= 0, size <= Self.maxIo else { throw .invalid }
        let handle = try handle(fh)
        if let descriptor = handle.descriptor { return try Self.read(descriptor, offset: offset, size: size) }
        let descriptor = try at(handle.path) { (directory, name) throws(BrowserFolderFailure) in
            let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            guard descriptor >= 0 else { throw .last }
            return descriptor
        }
        defer { Darwin.close(descriptor) }
        if let ifMatch, try BrowserFolderAttr(descriptor: descriptor).etag != ifMatch { throw .stale }
        return try Self.read(descriptor, offset: offset, size: size)
    }

    /// Writes `bytes` into the file `fh`, opened to write, at `offset`.
    func write(_ fh: Int, offset: Int64, bytes: Data) throws(BrowserFolderFailure) {
        guard !isClosed else { throw .gone }
        guard !isReadOnly else { throw .readOnly }
        guard offset >= 0, bytes.count <= Self.maxIo else { throw .invalid }
        let handle = try handle(fh)
        guard let descriptor = handle.descriptor else { throw .badHandle }
        try bytes.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) throws(BrowserFolderFailure) in
            var written = 0
            while written < buffer.count {
                let count = pwrite(
                    descriptor, buffer.baseAddress! + written, buffer.count - written, off_t(offset) + off_t(written))
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { throw .last }
                written += count
            }
        }
        changes.changed([handle.path])
    }

    /// Closes every file the page left open and lets the folder go.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        for handle in handles.values {
            if let descriptor = handle.descriptor { Darwin.close(descriptor) }
        }
        handles.removeAll()
        changes.close()
        Darwin.close(root)
        if isScoped { url.stopAccessingSecurityScopedResource() }
    }

    private static func read(_ descriptor: Int32, offset: Int64, size: Int) throws(BrowserFolderFailure) -> Data {
        var data = Data(count: size)
        let count = try data.withUnsafeMutableBytes {
            (buffer: UnsafeMutableRawBufferPointer) throws(BrowserFolderFailure) -> Int in
            var total = 0
            while total < size {
                let count = pread(descriptor, buffer.baseAddress! + total, size - total, off_t(offset) + off_t(total))
                if count < 0, errno == EINTR { continue }
                guard count >= 0 else { throw .last }
                if count == 0 { break }
                total += count
            }
            return total
        }
        data.count = count
        return data
    }

    // MARK: - Actions - Paths

    /// Runs `body` with a descriptor of the folder `path` is in and its last
    /// component, opened from the folder without following a link.
    func at<T>(
        _ path: BrowserFolderPath, failingWalkAs walkFailure: BrowserFolderFailure? = nil,
        _ body: (Int32, String) throws(BrowserFolderFailure) -> T
    ) throws(BrowserFolderFailure) -> T {
        try path.withParent(in: root, failingWalkAs: walkFailure, body)
    }

    private func handle(_ fh: Int) throws(BrowserFolderFailure) -> Handle {
        guard let handle = handles[fh] else { throw .badHandle }
        return handle
    }

    // MARK: - Mutators

    /// Keeps `path` open, with `descriptor` when it was opened to write, and
    /// answers its handle.
    func keep(_ path: BrowserFolderPath, descriptor: Int32?) throws(BrowserFolderFailure) -> Int {
        guard handles.count < Self.mostHandles else {
            if let descriptor { Darwin.close(descriptor) }
            throw .tooManyHandles
        }
        nextHandle += 1
        handles[nextHandle] = Handle(path: path, descriptor: descriptor)
        return nextHandle
    }

    /// Closes the file `fh`, answering what it is now when it was opened to
    /// write.
    func release(_ fh: Int) throws(BrowserFolderFailure) -> BrowserFolderAttr? {
        guard let handle = handles.removeValue(forKey: fh) else { throw .badHandle }
        guard let descriptor = handle.descriptor else { return nil }
        defer { Darwin.close(descriptor) }
        let attr = try BrowserFolderAttr(descriptor: descriptor)
        changes.changed([handle.path])
        return attr
    }
}
