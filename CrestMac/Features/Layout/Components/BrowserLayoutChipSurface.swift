import SwiftUI

/// What a tab, folder or split's tab wears in the strip: the look the
/// person chose for tabs, the ink that reads on it, and the window's
/// selection as it glides between chips.
struct BrowserLayoutChipSurface: ViewModifier {
    // MARK: - Variables

    let space: SpaceModel
    /// The tabs the chip wears the window's selection for, or none where it
    /// draws its own.
    let selectionTabIDs: [UUID]
    /// Whether the chip shows the window's tab.
    let isSelected: Bool
    let isHovering: Bool

    @Environment(\.browserLayoutSelection) private var selection

    /// The colour the selection wears, as the sidebar's tabs wear it.
    private var accent: Color {
        (BrowserDeviceAppearanceStore.shared.tabs.color ?? space.settings.paint.primary).color
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let look = Self.look(of: selectionTabIDs, isSelected: isSelected, in: selection)
        content
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: BrowserDeviceAppearanceStore.shared.tabs, accent: accent, isPinned: false,
                    isSelected: look.readsSelected, isHovering: isHovering && !look.readsSelected,
                    drawsSelection: look.drawsSurface, cornerRadius: BrowserLayoutPlan.chipRadius)
            )
            .modifier(BrowserSelectedTabRowAppearance(isSelected: look.readsSelected))
            .modifier(
                BrowserLayoutSelectionPlace(
                    tabIDs: selectionTabIDs, cornerRadius: BrowserLayoutPlan.chipRadius, accent: accent,
                    isPinned: false)
            )
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// What a chip draws of the selection: what the window's `selection` on
    /// its way says of `tabIDs`, or all of it where the chip shows the
    /// window's tab.
    static func look(
        of tabIDs: [UUID], isSelected: Bool, in selection: BrowserLayoutSelection?
    ) -> BrowserSidebarRowLook {
        (tabIDs.isEmpty ? nil : selection?.look(of: tabIDs)) ?? (isSelected ? .selected : .resting)
    }
}
