import SwiftUI

struct BrowserPeekDestinationControl: View {
    // MARK: - Static Variables

    private static let separatorOpacity = 0.16
    private static let separatorWidth: CGFloat = 0.5
    private static let separatorHeight: CGFloat = 22

    // MARK: - Variables

    let browser: BrowserStore
    let selectedSpaceID: UUID
    var style = BrowserPeekControlStyle.actionBar
    let openInSpace: (BrowserSpaceRuntimeAssignment) -> Void
    var openInSpaceInBackground: ((BrowserSpaceRuntimeAssignment) -> Void)? = nil
    var heldKeysOpenInBackground: (() -> Bool)? = nil

    private var selectedSpace: BrowserSpaceIdentity? {
        browser.spaceModel(selectedSpaceID)?.identity
    }

    private var spaceTint: Color {
        guard let selectedSpace else { return CrestBrandTheme.accent }
        return (selectedSpace.branding.colors.first ?? SpaceBranding.fallbackColor).color
    }

    var body: some View {
        HStack(spacing: 0) {
            BrowserPeekDestinationPrimaryButton(
                selectedSpace: selectedSpace,
                style: style,
                openInSelectedSpace: openInSelectedSpace,
                openInSelectedSpaceInBackground: openInSpaceInBackground.map { openInBackground in
                    {
                        guard let selectedSpace else { return }
                        openInBackground(selectedSpace.assignment)
                    }
                },
                heldKeysOpenInBackground: heldKeysOpenInBackground
            )

            Rectangle()
                .fill(.primary.opacity(Self.separatorOpacity))
                .frame(
                    width: Self.separatorWidth,
                    height: Self.separatorHeight
                )
                .accessibilityHidden(true)

            BrowserPeekDestinationMenu(
                browser: browser,
                selectedSpace: selectedSpace,
                style: style,
                openInSpace: openInSpace
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: style.fillsWidth ? .infinity : nil)
        .frame(height: style.height)
        .browserReadableForeground(over: spaceTint)
        .contentShape(style.shape)
        .crestGlass(tint: spaceTint, in: style.shape)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("peek-space-control")
    }

    private func openInSelectedSpace() {
        guard let selectedSpace else { return }
        openInSpace(selectedSpace.assignment)
    }
}
