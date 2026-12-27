import SwiftUI

/// The small struck-out eye the layout editor draws over the corner of a
/// button that leaves its row while it can't run, and which the editor always
/// shows. It keeps clear of the button's icon: against the corner in a
/// button's own cell, and in from it where the button is drawn larger.
struct BrowserLayoutEditorHidingMark: ViewModifier {
    // MARK: - Static Variables

    private static let size: CGFloat = 7
    /// How large a button draws before the mark stands in from its corner.
    private static let largeCell: CGFloat = 48

    // MARK: - Variables

    let isOn: Bool

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.overlay {
            if isOn {
                GeometryReader { proxy in
                    Image(systemName: "eye.slash")
                        .font(.system(size: Self.size, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(min(proxy.size.width, proxy.size.height) < Self.largeCell ? 0 : CrestSpacing.small)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomTrailing)
                }
                .accessibilityHidden(true)
            }
        }
    }
}
