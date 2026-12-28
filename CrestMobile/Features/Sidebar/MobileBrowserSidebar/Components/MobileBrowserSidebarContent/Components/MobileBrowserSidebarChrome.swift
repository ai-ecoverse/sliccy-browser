import SwiftUI

struct MobileBrowserSidebarChrome: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.spacePagerPresentation) private var spacePagerPresentation
    @Environment(\.mobileSideArrangement) private var arrangement

    let configuration: MobileBrowserSidebarContentConfiguration

    var body: some View {
        VStack(spacing: 0) {
            if let arrangement {
                MobileLayoutSidebarHead(arrangement: arrangement, configuration: configuration)
            } else {
                MobileBrowserSidebarTopChrome(configuration: configuration)

                BrowserSpaceSwitcher(
                    browser: configuration.context.browser,
                    capabilities: configuration.context.capabilities,
                    selectSpace: chooseSpace
                )
            }
        }
        .modifier(
            SpaceForegroundBlend(
                spaces: configuration.context.availableSpaces,
                selectedSpaceID: configuration.context.browser.shownSpace?.id)
        )
        // A touch lift is a system drag session, and it reaches only the drop
        // interactions it passes over. The Space pages below feed their own
        // lists; without a feed here the picker never sees the pointer, and a
        // tab cannot be dropped on a Space.
        .modifier(
            MobileBrowserReorderDropFeed(
                browser: configuration.context.browser,
                spaceAccess: configuration.context.spaceAccess
            )
        )
        // The system draws the dragged preview on a touch device, so the reason a
        // Space refuses the tab is shown here, under the picker, while the finger
        // is over it. Releasing ends the drag and clears it with the refusal.
        .overlay(alignment: .bottom) {
            if let message = sidebarInteraction.sidebarReorderState.picture.constraintMessage {
                Label(message, systemImage: "nosign")
                    .font(CrestTypography.metadata)
                    .padding(CrestSpacing.small)
                    .background {
                        CrestSurfaceLayer(shape: .rect(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(depth: 0)))
                    }
                    .frame(maxWidth: 280)
                    .alignmentGuide(.bottom) { $0[.top] - CrestSpacing.small }
                    .allowsHitTesting(false)
            }
        }
    }

    /// A Space chosen in the switcher slides in before the window selects
    /// it, so the slide doesn't wait for the window to lay the Space out.
    private func chooseSpace(_ spaceID: UUID) {
        guard spacePagerPresentation?.choose(spaceID) != true else { return }
        configuration.context.selectSpace(spaceID)
    }
}
