import UIKit
import UniformTypeIdentifiers

/// The Files picker that chooses documents to open as tabs, of which it hands
/// Crest copies of its own. The picker is its own delegate, which it holds
/// while it shows.
@MainActor
final class MobileLocalFilePickerController: UIDocumentPickerViewController, UIDocumentPickerDelegate {
    // MARK: - Variables

    private let open: @MainActor ([URL]) -> Void

    // MARK: - Initializers

    init(contentTypes: [UTType], open: @escaping @MainActor ([URL]) -> Void) {
        self.open = open
        super.init(forOpeningContentTypes: contentTypes, asCopy: true)
        allowsMultipleSelection = true
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Choosing

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        open(urls)
    }
}
