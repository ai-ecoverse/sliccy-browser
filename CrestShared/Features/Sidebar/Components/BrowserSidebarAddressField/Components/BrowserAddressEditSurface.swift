import SwiftUI

/// Extend the touching ends beyond their clips so the two halves share one outline.
struct BrowserAddressEditSurface: View {
    // MARK: - Variables

    var extensionBelow: CGFloat = 0
    var joinsAbove = false
    var accent: Color? = nil

    @Environment(\.spaceChromeAccent) private var spaceAccent

    // MARK: - Actions - Presentation

    var body: some View {
        let appearance = BrowserDeviceAppearanceStore.shared.address
        let radius = BrowserSidebarMetrics.layerCornerRadius()
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let extensionLength = max(radius * 2, CrestLayout.hairline)
        let edge =
            appearance.usesAccentWhenEditing
            ? accent ?? appearance.color?.color ?? spaceAccent ?? SpaceBranding.fallbackColor.color
            : CrestBrandTheme.line
        shape.fill(CrestBrandTheme.flyout)
            .overlay { shape.strokeBorder(edge, lineWidth: CrestLayout.hairline) }
            .padding(.top, joinsAbove ? -extensionLength : 0)
            .padding(.bottom, -extensionBelow)
            .clipped()
    }
}
