import Foundation

/// The folders a person handed pages in Crest, each kept as the platform's
/// bookmark of it, so a page finds its folder again after a reload or a
/// relaunch without asking. A grant belongs to the Space's profile and the
/// origin it was picked for, and no other page reaches it. The grants stay on
/// this device, in a file of their own.
@MainActor
final class BrowserFolderGrants {
    // MARK: - Types

    struct Grant: Codable, Equatable, Sendable {
        /// What the page names it by, `crest:<id>`.
        let source: String
        let profileID: UUID
        let origin: String
        let name: String
        var bookmark: Data
    }

    // MARK: - Static Variables

    static let shared = BrowserFolderGrants()

    // MARK: - Variables

    private let file: URL
    private var grants: [String: Grant]

    // MARK: - Initializers

    init(file: URL = URL.applicationSupportDirectory.appendingPathComponent("FolderGrants.json")) {
        self.file = file
        let kept = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Grant].self, from: $0) } ?? []
        grants = Dictionary(kept.map { ($0.source, $0) }, uniquingKeysWith: { _, last in last })
    }

    // MARK: - Actions - Granting

    /// Grants `url`, a folder the person just picked, to pages of `origin` in
    /// the profile `profileID`. A folder the picker handed over can be
    /// bookmarked only while its access is open.
    func grant(_ url: URL, profileID: UUID, origin: String) throws -> Grant {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(
            options: BrowserPlatformDownloadPreferences.bookmarkCreationOptions, includingResourceValuesForKeys: nil,
            relativeTo: nil)
        let grant = Grant(
            source: "crest:\(UUID().uuidString.lowercased())", profileID: profileID, origin: origin,
            name: BrowserPlatformDownloadPreferences.displayName(of: url), bookmark: bookmark)
        grants[grant.source] = grant
        save()
        return grant
    }

    /// The folder `source` names, for a page of `origin` in `profileID`. The
    /// bookmark names the folder, not its path, so one that moved is still
    /// found, and its bookmark is renewed.
    func url(of source: String, profileID: UUID, origin: String) throws(BrowserFolderFailure) -> URL {
        guard var grant = grants[source], grant.profileID == profileID, grant.origin == origin else {
            throw .unknownFolder
        }
        var isStale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: grant.bookmark,
                options: BrowserPlatformDownloadPreferences.bookmarkResolutionOptions, relativeTo: nil,
                bookmarkDataIsStale: &isStale)
        else { throw .unreachable }
        if isStale {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let renewed = try? url.bookmarkData(
                options: BrowserPlatformDownloadPreferences.bookmarkCreationOptions,
                includingResourceValuesForKeys: nil, relativeTo: nil)
            {
                grant.bookmark = renewed
                grants[source] = grant
                save()
            }
        }
        return url
    }

    // MARK: - Mutators

    /// Drops the grant `source`, when it is one of this page's. The folder
    /// itself is untouched.
    func forget(_ source: String, profileID: UUID, origin: String) {
        guard let grant = grants[source], grant.profileID == profileID, grant.origin == origin else { return }
        grants[source] = nil
        save()
    }

    /// Drops every grant of the profiles `deletion` erases.
    func forgetAll(for deletion: SpaceDeletionState) {
        let erasing = Set(deletion.erasing)
        let kept = grants.filter { !erasing.contains($0.value.profileID) }
        guard kept.count != grants.count else { return }
        grants = kept
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(grants.values.sorted { $0.source < $1.source })
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // A grant that isn't kept is asked for again after a relaunch.
        }
    }
}
