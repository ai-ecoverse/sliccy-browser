#if SLICCY && !os(macOS)
    import Foundation
    import os

    /// The files WebKit left behind in earlier launches: one for each file a
    /// page wrote with `createWritable()`, which WebKit never deletes once the
    /// stream is closed. SLICC writes thousands a day. They lie in the app's
    /// own temporary folder, where they'd take up the device's storage.
    ///
    /// Only the names and file numbers found before the app starts WebKit are
    /// ever deleted, so a stream of this launch never loses its file.
    struct SliccyWritableStreamLeftovers: Sendable {
        // MARK: - Types

        /// What `remove()` deleted.
        struct Removed: Equatable, Sendable {
            var count = 0
            var bytes: Int64 = 0
        }

        // MARK: - Static Variables

        private static let prefix = "FileSystemWritableStream"
        /// How long the files stay after launch. WebKit's networking process of
        /// the launch before may still be saving a stream's file when the app
        /// opens again at once. It exits at most ten seconds after its app is gone.
        private static let grace = Duration.seconds(30)
        private static let log = Logger(subsystem: DiagnosticLog.subsystem, category: "WritableStreamLeftovers")

        // MARK: - Variables

        private let folder: URL
        /// Each file's number by its name.
        private let files: [String: ino_t]

        // MARK: - Initializers

        /// Lists the leftovers in `folder`, none if it can't be read.
        init(in folder: URL) {
            self.folder = folder
            var files: [String: ino_t] = [:]
            if let directory = opendir(folder.path), let nameOffset = MemoryLayout<dirent>.offset(of: \.d_name) {
                while let entry = readdir(directory) {
                    guard entry.pointee.d_type == DT_REG else { continue }
                    let name = String(
                        cString: (UnsafeRawPointer(entry) + nameOffset).assumingMemoryBound(to: CChar.self))
                    if name.hasPrefix(Self.prefix) { files[name] = entry.pointee.d_ino }
                }
                closedir(directory)
            }
            self.files = files
        }

        // MARK: - Actions - Launch

        /// Lists what earlier launches left, and deletes it in the background a
        /// while later. Call it before anything in the app uses WebKit. On a
        /// Mac, WebKit keeps these files where the iPad app can't reach them.
        static func removeAfterLaunch() {
            guard !ProcessInfo.processInfo.isiOSAppOnMac else { return }
            let leftovers = Self(
                in: FileManager.default.temporaryDirectory
                    .appendingPathComponent("com.apple.WebKit.Networking", isDirectory: true))
            guard !leftovers.files.isEmpty else { return }
            Task.detached(priority: .utility) {
                try? await Task.sleep(for: grace)
                let removed = leftovers.remove()
                log.notice(
                    "Deleted WebKit's leftovers: \(removed.count, privacy: .public), \(removed.bytes, privacy: .public) bytes"
                )
            }
        }

        // MARK: - Actions - Removing

        /// Deletes the listed files, except where another file has taken the
        /// name since.
        func remove() -> Removed {
            var removed = Removed()
            for (name, number) in files {
                let path = folder.appendingPathComponent(name).path
                var status = stat()
                guard lstat(path, &status) == 0, status.st_ino == number, unlink(path) == 0 else { continue }
                removed.count += 1
                removed.bytes += Int64(status.st_size)
            }
            return removed
        }
    }
#endif
