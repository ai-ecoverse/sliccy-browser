import SwiftUI

/// The layout editor's title, short where its whole name has no room.
struct MobileLayoutEditorTitle: View {
    // MARK: - Variables

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text("Customize Layout")
            Text("Layout")
        }
        .font(CrestTypography.sectionHeading(at: textSize))
        .foregroundStyle(CrestBrandTheme.textDisplay)
        .lineLimit(1)
        .accessibilityElement()
        .accessibilityLabel(Text("Customize Layout"))
        .accessibilityAddTraits(.isHeader)
    }
}
