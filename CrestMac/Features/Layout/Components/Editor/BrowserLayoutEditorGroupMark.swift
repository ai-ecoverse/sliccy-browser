import SwiftUI

/// The plus in the middle of an empty group in the layout editor, where a
/// button dropped goes in. What draws the group outlines it in dashes.
struct BrowserLayoutEditorGroupMark: View {
    // MARK: - Static Variables

    private static let symbolSize: CGFloat = 11

    // MARK: - Actions - Presentation

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: Self.symbolSize, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}
