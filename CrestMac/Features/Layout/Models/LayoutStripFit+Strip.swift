import Foundation

extension LayoutStripFit {
    // MARK: - Actions - Reading

    /// How wide the heading of the folder `folderID` draws: as the core
    /// fitted it, or as a narrow folder's symbol for a folder that came after.
    func headingWidth(of folderID: UUID) -> CGFloat {
        CGFloat(headings.first { $0.folderID == folderID }?.width ?? least)
    }
}
