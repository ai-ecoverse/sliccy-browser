import SwiftUI

/// Inks a folder's heading in a bar as the sidebar inks its title: with its
/// color as it reads on what the heading stands on where the person tints the
/// titles of its kind, and in plain ink otherwise. It stands inside the chip's
/// surface, which decides whether that is light or dark while the folder is
/// selected.
struct BrowserLayoutFolderHeadingInk: ViewModifier {
    // MARK: - Variables

    let color: BrandColor
    let tintsTitle: Bool

    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.foregroundStyle(tintsTitle ? color.folderInk(over: colorScheme).title.color : .primary)
    }
}
