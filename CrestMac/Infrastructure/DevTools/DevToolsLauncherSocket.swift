import Darwin
import Foundation
import Security

/// The browser's end of the socket Sliccy, the launcher, listens on: a Unix
/// domain socket in the app group the two apps share. The browser dials it,
/// and talks only to a launcher macOS vouches for: one running as this user
/// whose code signature meets the launcher's requirement, checked from the
/// socket's own audit token before anything is written. Lines go both ways,
/// one JSON object each; what arrives is split on the socket's own queue and
/// handed to `receive`, and `send` writes a line after those sent before it.
final class DevToolsLauncherSocket: @unchecked Sendable {
    // MARK: - Types

    /// Why the browser couldn't reach the launcher.
    enum Failure: Error, Equatable {
        /// Nothing listens at the socket's path: Sliccy isn't running, or has
        /// its link off.
        case absent
        /// What listens hung up before macOS could say who it was.
        case hungUp
        /// What listens isn't Sliccy, as its signature shows.
        case impostor
        /// The system refused the socket, with `code`.
        case system(code: Int32)
    }

    // MARK: - Static Variables

    /// The longest line either side sends: one DevTools message, as large as
    /// the port takes, escaped into a string, with room for its frame.
    static let maximumLineLength = 2 * DevToolsWebSocket.maximumMessageBytes + 64 * 1024

    // MARK: - Variables

    private let queue = DispatchQueue(label: "ai.sliccy.browser.devtools.launcher")
    private let channel: DispatchIO
    // Touched only on `queue`: what arrived after the last complete line, the
    // writes not yet finished, and whether the socket is ending or ended.
    private var pending = Data()
    private var writing = 0
    private var closing = false
    private var ended = false

    // MARK: - Initializers

    /// Takes over `descriptor`, a connected socket.
    init(descriptor: Int32) {
        channel = DispatchIO(type: .stream, fileDescriptor: descriptor, queue: queue) { _ in Darwin.close(descriptor) }
        channel.setLimit(lowWater: 1)
    }

    // MARK: - Actions - Connecting

    /// Dials the launcher at `path` and answers the socket once the program
    /// listening there meets `requirement`, the code requirement of Sliccy.
    /// It blocks only for as long as a local connect takes.
    static func connect(to path: String, requirement: String) throws(Failure) -> DevToolsLauncherSocket {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw .system(code: errno) }
        var noSignal: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let fits = withUnsafeMutableBytes(of: &address.sun_path) { bytes in
            let utf8 = Array(path.utf8)
            guard utf8.count < bytes.count else { return false }
            bytes.copyBytes(from: utf8)
            return true
        }
        let connected =
            fits
            && withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            } == 0
        guard connected else {
            let code = errno
            Darwin.close(descriptor)
            // Nothing at the path, or a socket nothing answers any more.
            if !fits || code == ENOENT || code == ECONNREFUSED { throw .absent }
            throw .system(code: code)
        }
        do throws(Failure) {
            guard try isLauncher(descriptor, requirement: requirement) else { throw .impostor }
        } catch {
            Darwin.close(descriptor)
            throw error
        }
        return DevToolsLauncherSocket(descriptor: descriptor)
    }

    /// Whether the program listening at the other end of `descriptor` runs as
    /// this user and meets `requirement`, by the audit token macOS keeps for
    /// the connection rather than anything the program says. macOS forgets
    /// both once the program hangs up.
    private static func isLauncher(_ descriptor: Int32, requirement text: String) throws(Failure) -> Bool {
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(descriptor, &user, &group) == 0 else { throw .hungUp }
        guard user == getuid() else { return false }
        var token = audit_token_t()
        var length = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &length) == 0 else { throw .hungUp }
        let data = withUnsafeBytes(of: &token) { Data($0) }
        var code: SecCode?
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement,
            SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: data] as CFDictionary, [], &code)
                == errSecSuccess, let code
        else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    // MARK: - Actions - Lines

    /// Starts reading: each complete line goes to `receive`, and `ended` runs
    /// once when the launcher hangs up, the socket fails, a line is longer
    /// than `maximumLineLength` or `close` ends it.
    func open(receive: @escaping @Sendable (Data) -> Void, ended: @escaping @Sendable () -> Void) {
        channel.read(offset: 0, length: Int.max, queue: queue) { [self] done, data, error in
            if let data, !data.isEmpty { take(data, receive: receive) }
            guard done || error != 0 else { return }
            finish()
            ended()
        }
    }

    /// Writes `line` and a newline after everything sent before.
    func send(_ line: Data) {
        let message = line + [0x0A]
        queue.async { [self] in
            guard !ended, !closing else { return }
            writing += 1
            message.withUnsafeBytes { bytes in
                channel.write(offset: 0, data: DispatchData(bytes: bytes), queue: queue) { [self] done, _, _ in
                    guard done else { return }
                    writing -= 1
                    if closing, writing == 0 { finish() }
                }
            }
        }
    }

    /// Ends the socket once everything sent before is written.
    func close() {
        queue.async { [self] in
            closing = true
            if writing == 0 { finish() }
        }
    }

    // MARK: - Mutators

    private func take(_ data: DispatchData, receive: (Data) -> Void) {
        guard !ended, !closing else { return }
        pending.append(contentsOf: data)
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending[pending.startIndex..<newline]
            pending.removeSubrange(pending.startIndex...newline)
            guard line.count <= Self.maximumLineLength else {
                finish()
                return
            }
            if !line.isEmpty { receive(Data(line)) }
        }
        if pending.count > Self.maximumLineLength { finish() }
    }

    /// Stops reading and writing and releases the socket. The read in
    /// progress then reports that it is done.
    private func finish() {
        guard !ended else { return }
        ended = true
        pending = Data()
        channel.close(flags: .stop)
    }
}
