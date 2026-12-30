import PDFKit

extension PDFDocument {
    // MARK: - Actions - Printing

    /// Whether every page fits on `paper` at its own size, turned if it must be.
    func fits(_ paper: NSSize) -> Bool {
        // A paper size rounds to whole points, so a page may pass it by less than one.
        let shorter = min(paper.width, paper.height) + 1
        let longer = max(paper.width, paper.height) + 1
        return (0..<pageCount).compactMap(page(at:)).allSatisfy {
            let size = $0.bounds(for: .cropBox).size
            return min(size.width, size.height) <= shorter && max(size.width, size.height) <= longer
        }
    }
}
