import Foundation

extension ImportSource {
    // MARK: - Static Variables

    /// The person's home folder, where other browsers keep their data, even
    /// when this process runs in a sandbox container of its own. There
    /// Foundation answers with the container for every way of asking, so the
    /// account's own record is read.
    static var hostHomeDirectory: URL {
        resolvedHomeDirectory(
            currentHome: FileManager.default.homeDirectoryForCurrentUser,
            accountHome: getpwuid(getuid()).map {
                URL(fileURLWithFileSystemRepresentation: $0.pointee.pw_dir, isDirectory: true, relativeTo: nil)
            }
        )
    }

    // MARK: - Variables

    /// Where the browser keeps its data in the person's home folder.
    var defaultDataDirectory: URL {
        dataDirectory(in: Self.hostHomeDirectory)
    }

    // MARK: - Actions - Folders

    static func resolvedHomeDirectory(currentHome: URL, accountHome: URL?) -> URL {
        accountHome ?? currentHome
    }

    /// Where the browser keeps its data in `homeDirectory`.
    func dataDirectory(in homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent(dataFolder, isDirectory: true)
    }

    /// What the browser keeps in `directory`, as the core finds it; nothing
    /// when the core cannot look.
    func importData(in directory: URL) -> ImportData {
        (try? CrestCore.answer(FindImportData(source: self, folder: directory.path)))
            ?? ImportData(profiles: [], passwordStores: [])
    }
}
