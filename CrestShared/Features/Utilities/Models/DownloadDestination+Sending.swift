import Foundation

extension DownloadDestination {
    /// Hands the file at `fileURL` to this destination through `opener`, by
    /// its method for the part of the system the destination names.
    @MainActor func send(_ fileURL: URL, to opener: some BrowserFileDestinationOpener) {
        switch kind {
        case .open: opener.openFile(fileURL)
        case .reveal: opener.revealFile(fileURL)
        case .preview: opener.previewFile(fileURL)
        case .share: opener.shareFile(fileURL)
        case .saveToFiles: opener.saveFileToFiles(fileURL)
        }
    }
}
