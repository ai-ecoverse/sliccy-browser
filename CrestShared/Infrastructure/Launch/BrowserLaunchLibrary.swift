import CryptoKit
import Foundation

/// The library one launch opens: where the core keeps it, and how it opens.
/// Opening touches nothing the main thread owns, so a launch opens it on a
/// thread of its own; see `BrowserApplicationLaunch`.
struct BrowserLaunchLibrary: Sendable {
    // MARK: - Variables

    let launchEnvironment: BrowserLaunchEnvironment
    /// Whether the device shows more than one window, which the main thread
    /// alone can ask.
    var opensSeveralWindows = true

    // MARK: - Actions - Opening

    /// Opens the one core this launch creates, keeping its library in
    /// `directory()`. A library the core cannot use is a startup failure the
    /// recovery screen answers. The first launch after an update moves an
    /// older session file into the library here, which takes seconds when the
    /// file is large.
    func open() throws -> CrestCore.Opened {
        let directory: URL?
        do { directory = try self.directory() } catch {
            throw BrowserSessionStartupFailure(storageDirectory: nil, underlying: error)
        }
        do {
            return try CrestCore.open(
                AppConfiguration(storageDirectory: directory?.path, opensSeveralWindows: opensSeveralWindows))
        } catch {
            throw BrowserSessionStartupFailure(storageDirectory: directory, underlying: error)
        }
    }

    /// Where the core keeps this launch's library: the installed app's
    /// directory, or the one a persistent review launch keeps apart from it.
    /// Nil keeps the session in memory.
    func directory() throws -> URL? {
        let isolationID = launchEnvironment.persistentIsolationID
        guard !launchEnvironment.requiresIsolation || isolationID != nil else { return nil }
        var directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        .appendingPathComponent(ProductIdentity.storageDirectoryName, isDirectory: true)
        .appendingPathComponent("ControlPlane", isDirectory: true)
        if launchEnvironment.requiresIsolation, let isolationID {
            let namespace = SHA256.hash(data: Data(isolationID.utf8)).map { String(format: "%02x", $0) }.joined()
            directory = directory.appendingPathComponent("Isolated", isDirectory: true)
                .appendingPathComponent(namespace, isDirectory: true)
        }
        return directory
    }
}
