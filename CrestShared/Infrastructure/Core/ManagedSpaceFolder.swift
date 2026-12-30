import Foundation
import Synchronization

/// The folder the core keeps the managed account's Space in, for what the app
/// keeps of that Space beside it: tab state, session cookies and downloads. So
/// one folder holds all of it, for the device's management to protect and the
/// core to remove in a wipe. Only an app under device management names one;
/// without it, every file goes where it always does.
final class ManagedSpaceFolder: Sendable {
    // MARK: - Types

    private struct Kept {
        let spaceID: UUID
        let profileID: UUID
        let url: URL
    }

    // MARK: - Static Variables

    static let shared = ManagedSpaceFolder()
    /// As the core's `ManagedSpaceStore` names it.
    private static let name = "ManagedSpace"

    // MARK: - Variables

    private let kept = Mutex<Kept?>(nil)

    /// The folder, once the Space is known.
    var url: URL? { kept.withLock { $0?.url } }

    // MARK: - Actions - Folders

    /// What the app keeps under `name` for `profileID`, when it is the
    /// managed Space's.
    func directory(named name: String, forProfile profileID: UUID) -> URL? {
        kept.withLock { $0.flatMap { $0.profileID == profileID ? $0.url : nil } }?
            .appendingPathComponent(name, isDirectory: true)
    }

    /// Where the managed Space `spaceID` keeps its downloads, or nil for any
    /// other.
    func downloads(forSpace spaceID: UUID) -> URL? {
        kept.withLock { $0.flatMap { $0.spaceID == spaceID ? $0.url : nil } }?
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    /// Where a file on its way to `destination` waits, when that lies in the
    /// folder.
    func staging(for destination: URL) -> URL? {
        guard let url, destination.standardizedFileURL.path.hasPrefix(url.standardizedFileURL.path + "/") else {
            return nil
        }
        return url.appendingPathComponent("Download Staging", isDirectory: true)
    }

    // MARK: - Mutators

    /// `space` is the managed one, which the core keeps in its folder in `storage`.
    @MainActor
    func keep(_ space: SpaceModel, in storage: URL) {
        let folder = Kept(
            spaceID: space.id, profileID: space.ownProfileID,
            url: storage.appendingPathComponent(Self.name, isDirectory: true))
        kept.withLock { $0 = folder }
    }
}
