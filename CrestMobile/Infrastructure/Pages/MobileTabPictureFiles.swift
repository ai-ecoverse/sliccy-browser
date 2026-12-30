import CryptoKit
import Foundation

/// The files that keep pictures of open tabs on an iPhone or iPad from one
/// launch to the next, and the only code in Crest that writes one. What may be
/// kept is `MobileTabPictureArchive`'s to say.
///
/// Each picture is a file named by its tab and nothing else: no address, title
/// or Space, in the name or in the file. The folder stays out of backups, and
/// the files can't be read while the device is locked. Every write, read and
/// removal runs on one queue in the order it was asked for, so a picture
/// removed after it was written is gone.
final class MobileTabPictureFiles: Sendable {
    // MARK: - Static Variables

    private static let folderName = "TabPictures"
    private static let fileExtension = "jpg"
    /// How many pictures are kept. The oldest go first.
    private static let capacity = 100

    // MARK: - Variables

    let folder: URL
    private let queue = DispatchQueue(label: "com.pauldavis.crest.tab-pictures", qos: .utility)

    // MARK: - Initializers

    init(folder: URL) {
        self.folder = folder
    }

    /// The files of this launch, or nil when it keeps none: an isolated launch
    /// keeps its own apart, and a test or a preview keeps none.
    static func forLaunch(_ environment: BrowserLaunchEnvironment) -> MobileTabPictureFiles? {
        guard
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        let folder =
            support
            .appendingPathComponent(ProductIdentity.storageDirectoryName, isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        guard environment.requiresIsolation else { return MobileTabPictureFiles(folder: folder) }
        guard !environment.isXCTestRuntime, !environment.isSwiftUIPreviewRuntime,
            let identity = environment.persistentIsolationID
        else { return nil }
        let namespace = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        return MobileTabPictureFiles(
            folder:
                folder
                .appendingPathComponent("Isolated", isDirectory: true)
                .appendingPathComponent(namespace, isDirectory: true))
    }

    // MARK: - Actions - Reading

    /// The picture kept of `tabID`, or nil when there is none or the device is
    /// locked. A card on screen waits for it, so it goes ahead of what else
    /// the queue holds as fast as the order allows.
    func read(_ tabID: UUID) async -> BrowserTabPicture? {
        await withCheckedContinuation { continuation in
            queue.async(qos: .userInitiated, flags: .enforceQoS) { [self] in
                continuation.resume(returning: storedPicture(of: tabID))
            }
        }
    }

    /// Waits until everything asked for so far is done.
    func flush() async {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
    }

    // MARK: - Actions - Keeping

    /// Keeps `picture` as the one of `tabID`, in place of the last. One that
    /// can't be written, as while the device is locked, is not kept.
    func write(_ picture: BrowserTabPicture, of tabID: UUID) {
        queue.async { [self] in
            do {
                try prepareFolder()
                try picture.data.write(to: file(of: tabID), options: [.atomic, .completeFileProtection])
            } catch {
                return
            }
            enforceCapacity()
        }
    }

    /// Removes every picture but those of `tabIDs`.
    func keepOnly(_ tabIDs: Set<UUID>) {
        queue.async { [self] in
            let kept = Set(tabIDs.map(\.uuidString))
            for file in storedFiles() where !kept.contains(file.deletingPathExtension().lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Removes the pictures of `tabIDs`.
    func remove(_ tabIDs: Set<UUID>) {
        queue.async { [self] in
            for tabID in tabIDs { try? FileManager.default.removeItem(at: file(of: tabID)) }
        }
    }

    // MARK: - Actions - Files

    private func file(of tabID: UUID) -> URL {
        folder.appendingPathComponent(tabID.uuidString).appendingPathExtension(Self.fileExtension)
    }

    /// Makes the folder where there is none, protected as its files are, and
    /// keeps it out of backups before anything lies in it.
    private func prepareFolder() throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
        var folder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    private func storedPicture(of tabID: UUID) -> BrowserTabPicture? {
        let file = file(of: tabID)
        guard let data = try? Data(contentsOf: file) else { return nil }
        return BrowserTabPicture(kept: data, takenAt: writtenAt(file))
    }

    private func enforceCapacity() {
        let files = storedFiles()
        guard files.count > Self.capacity else { return }
        let oldestFirst = files.map { (file: $0, writtenAt: writtenAt($0)) }.sorted { $0.writtenAt < $1.writtenAt }
        for entry in oldestFirst.prefix(files.count - Self.capacity) {
            try? FileManager.default.removeItem(at: entry.file)
        }
    }

    private func writtenAt(_ file: URL) -> Date {
        (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private func storedFiles() -> [URL] {
        let contents =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]))
            ?? []
        return contents.filter { $0.pathExtension == Self.fileExtension }
    }
}
