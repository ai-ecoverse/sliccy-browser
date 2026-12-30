import SwiftUI

extension View {
    // MARK: - Actions - Accessibility

    /// Gives assistive technology nothing of what is drawn here while its
    /// Space is locked, whatever the views around it say of themselves. A safe
    /// area inset's contents stand apart from the view it insets, and take
    /// this themselves.
    func lockedSpaceAccessibility(_ isLocked: Bool) -> some View {
        accessibilityElement(children: isLocked ? .ignore : .contain)
            .accessibilityHidden(isLocked)
    }
}
