import Darwin
import Foundation

/// The keys one connection gives its folders, which a checked `mkdir` names
/// its parent by: the connection's own scope, then the folder's device,
/// inode and birth time. An inode is reused once its folder is deleted, but a
/// folder made in its place is born later, so its key differs; and a key
/// from another connection never matches.
struct BrowserFolderKeys: Sendable {
    // MARK: - Variables

    let scope: String

    // MARK: - Initializers

    init(scope: String = UUID().uuidString.lowercased()) {
        self.scope = scope
    }

    // MARK: - Actions - Keys

    func key(of status: stat) -> String {
        let birth = status.st_birthtimespec
        return [
            scope, String(UInt32(bitPattern: status.st_dev), radix: 16), String(UInt64(status.st_ino), radix: 16),
            String(birth.tv_sec, radix: 16), String(birth.tv_nsec, radix: 16),
        ].joined(separator: ".")
    }

    /// The key of the folder open as `descriptor`.
    func key(ofOpen descriptor: Int32) throws(BrowserFolderFailure) -> String {
        var status = stat()
        guard fstat(descriptor, &status) == 0 else { throw .last }
        guard status.st_mode & S_IFMT == S_IFDIR else { throw .staleParent }
        return key(of: status)
    }
}
