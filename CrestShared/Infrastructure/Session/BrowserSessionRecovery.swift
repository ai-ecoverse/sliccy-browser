import Foundation

/// A launch that could not open the core's session file, and what the recovery
/// screen may offer for it.
struct BrowserSessionStartupFailure: Error {
    /// The directory the core keeps its session in, when the launch got as far
    /// as naming one.
    let storageDirectory: URL?
    let underlying: Error

    /// The file was written by a newer release, which a restore must not undo.
    var requiresNewerApp: Bool {
        if (underlying as? Rejection)?.storageFromNewerApp != nil { return true }
        return false
    }

    /// The free disk space, in bytes, the launch needs to bring the session
    /// into this version's files, or nil when something else stopped it.
    /// Nothing is wrong with the session, so nothing needs restoring.
    var neededSpace: Int64? { (underlying as? Rejection)?.storageNeedsSpace?.bytes }

    var checkpointDate: Date? {
        guard !requiresNewerApp, neededSpace == nil, let storageDirectory else { return nil }
        return try? BrowserSessionRecovery.checkpointURL(in: storageDirectory)
            .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// Puts the recovery checkpoint in place of the file that failed. The core
    /// keeps the failed file and its sidecars beside it, and throws the
    /// rejection naming why it could not.
    func restore() throws {
        guard !requiresNewerApp, neededSpace == nil, let storageDirectory else {
            throw BrowserSessionRecovery.RecoveryError.unavailable
        }
        try CrestCore.restoreRecoveryCheckpoint(
            configuration: AppConfiguration(storageDirectory: storageDirectory.path))
    }
}

/// What the recovery screen reads beside the core's library. The core
/// writes its files, their recovery checkpoint and the cloud-recovery marker, and
/// consumes that marker itself when the cloud transport's state starts over;
/// this side only reports the checkpoint's age.
enum BrowserSessionRecovery {
    enum RecoveryError: Error {
        /// Nothing may be restored over this file.
        case unavailable
    }

    private static let checkpointName = "session.recovery.sqlite"

    static func checkpointURL(in directory: URL) -> URL { directory.appendingPathComponent(checkpointName) }
}
