import Darwin
import Foundation

/// A path a page names inside a folder: relative, `/`-separated, with `""`
/// for the folder itself. It never climbs out, so `..`, a leading `/` and NUL
/// are refused. Its parent is resolved through every link and must still lie
/// inside the folder, while its last component is taken as it is, so an
/// operation on a link acts on the link and the kernel follows links itself.
struct BrowserFolderPath: Sendable {
    // MARK: - Variables

    let components: [String]

    var isRoot: Bool { components.isEmpty }
    /// The path as a page names it, for change events.
    var relative: String { components.joined(separator: "/") }
    /// The path of the folder this one is in.
    var parent: Self { Self(components: components.dropLast()) }

    // MARK: - Initializers

    init(_ text: String) throws(BrowserFolderFailure) {
        guard !text.contains("\0") else { throw .invalid }
        guard !text.hasPrefix("/") else { throw .outside }
        let components = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !components.contains("..") else { throw .outside }
        self.init(components: components.filter { $0 != "." })
    }

    private init(components: some Sequence<String>) {
        self.components = Array(components)
    }

    // MARK: - Actions - Resolving

    /// The full path of this one under `root`, a folder's real path, with its
    /// parent's links resolved. A parent that leads out of `root` is
    /// refused.
    func resolved(in root: String) throws(BrowserFolderFailure) -> String {
        guard let last = components.last else { return root }
        let parentPath = ([root] + components.dropLast()).joined(separator: "/")
        guard let real = realpath(parentPath, nil) else { throw .last }
        defer { free(real) }
        let parent = String(cString: real)
        guard parent == root || parent.hasPrefix(root + "/") else { throw .outside }
        return parent + "/" + last
    }
}
