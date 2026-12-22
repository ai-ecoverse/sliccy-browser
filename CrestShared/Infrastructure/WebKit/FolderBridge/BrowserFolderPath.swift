import Darwin
import Foundation

/// A path a page names inside a folder: relative, `/`-separated, with `""`
/// for the folder itself. It never climbs out, so `..`, a leading `/` and NUL
/// are refused. It is opened one folder at a time from a descriptor of the
/// folder, never following a link, and the call acts on its last component
/// relative to the folder it is in. So nothing a page swaps in meanwhile, on
/// this connection or another, leads anywhere else, and the kernel follows
/// links itself.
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

    /// Runs `body` with a descriptor of the folder this path is in, opened
    /// from `root` without following a link, and the path's last component,
    /// `.` for the folder itself. A link or a file on the way is refused, as
    /// `walkFailure` when one is given.
    func withParent<T>(
        in root: Int32, failingWalkAs walkFailure: BrowserFolderFailure? = nil,
        _ body: (Int32, String) throws(BrowserFolderFailure) -> T
    ) throws(BrowserFolderFailure) -> T {
        guard let last = components.last else { return try body(root, ".") }
        var directory = root
        defer { if directory != root { Darwin.close(directory) } }
        for component in components.dropLast() {
            let next = openat(directory, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard next >= 0 else {
                let failure = BrowserFolderFailure.last
                let isLink = (try? BrowserFolderAttr(at: directory, name: component))?.isSymlink == true
                throw walkFailure ?? (isLink ? BrowserFolderFailure(errno: ELOOP) : failure)
            }
            if directory != root { Darwin.close(directory) }
            directory = next
        }
        return try body(directory, last)
    }
}
