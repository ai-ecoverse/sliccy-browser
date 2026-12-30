import SwiftUI

extension BrandColor {
    // MARK: - Static Variables

    private static let folderInks = CoreAnswerTable<FolderInk>(capacity: 256)

    // MARK: - Actions - Folder Appearance

    /// What a folder in this color is inked in over content in `scheme`, as
    /// the core works it out.
    func folderInk(over scheme: ColorScheme) -> FolderInkPaint {
        Self.folderInks.answer(to: FolderInk(color: self, window: scheme.textTone))
    }

    /// This color at `opacity`, flattened over an opaque `background`.
    func composited(opacity: Double, over background: BrandColor) -> BrandColor {
        let alpha = self.alpha * opacity
        return BrandColor(
            red: red * alpha + background.red * (1 - alpha),
            green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha))
    }
}

extension FolderInk: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(color)
        hasher.combine(window)
    }
}
