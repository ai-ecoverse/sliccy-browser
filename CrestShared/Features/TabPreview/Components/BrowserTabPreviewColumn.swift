import SwiftUI

/// Tells the window's tab preview where a side's card stands, so the card of
/// a row or tile it holds leans on its edge toward the page, on whichever
/// side of the window it stands.
struct BrowserTabPreviewColumn: ViewModifier {
    // MARK: - Types

    /// The side's part in the preview, which it owns.
    @MainActor
    final class Holder {}

    // MARK: - Variables

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @State private var holder = Holder()

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: { frame in
                sidebarInteraction?.tabPreview.set(column: frame, by: holder)
            }
            .onDisappear { sidebarInteraction?.tabPreview.set(column: nil, by: holder) }
    }
}

extension View {
    /// Tells the window's tab preview this is a side's card, whose rows' and
    /// tiles' cards lean on its edge toward the page.
    func browserTabPreviewColumn() -> some View {
        modifier(BrowserTabPreviewColumn())
    }
}
