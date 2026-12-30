import SwiftUI

/// How the Space switcher shows every Space, as a preview button for icons
/// and one for dots.
struct BrowserSpaceIconsAppearanceGroup: View {
    // MARK: - Variables

    private let appearance = BrowserDeviceAppearanceStore.shared
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        CrestSettingsGroup("Space icons", settings: [display]) {
            if sizeClass == .compact {
                choices(faceSize: CrestPreviewButtonMetrics.compactFace)
            } else {
                // A page beside a sidebar can be as narrow as a phone's.
                ViewThatFits(in: .horizontal) {
                    choices(faceSize: CrestPreviewButtonMetrics.regularFace)
                    choices(faceSize: CrestPreviewButtonMetrics.compactFace)
                }
            }
        }
    }

    private func choices(faceSize: CGFloat) -> some View {
        HStack(spacing: BrowserAppearancePreviewMetrics.spacing) {
            ForEach(SpaceIconDisplay.all, id: \.self) { display in
                CrestPreviewButton(
                    title: Text(display.title), isSelected: display == appearance.shownSpaceIcons,
                    previewSize: BrowserSpaceIconsAppearanceMetrics.previewSize, faceSize: faceSize,
                    snapshotKey: AnyHashable(["space-icons", display.name])
                ) {
                    withAnimation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion)) {
                        appearance.send(ChooseSpaceIconDisplay(display: display))
                    }
                } preview: {
                    Color.clear.overlay(alignment: .bottomLeading) {
                        BrowserOnboardingWindowPreview(
                            branding: look.previewBranding, symbol: look.previewSymbol,
                            name: String(localized: "Personal"), spaceIcons: display, companionLook: look
                        ) {
                            EmptyView()
                        }
                        .frame(
                            width: BrowserAppearancePreviewMetrics.previewSize.width,
                            height: BrowserAppearancePreviewMetrics.previewSize.height
                        )
                    }
                }
                .accessibilityIdentifier("space-icons-\(display.name)")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, CrestSpacing.medium)
    }

    // MARK: - Actions - Settings

    /// The look the previews wear: a house's, as a new Space's is.
    private var look: SetupLook { .heraldic }

    private var display: CrestResettableSetting {
        CrestResettableSetting(title: "Space icons", isDefault: appearance.spaceIcons == nil) {
            appearance.send(RestoreSpaceIconDisplay())
        }
    }
}

enum BrowserSpaceIconsAppearanceMetrics {
    /// The part of a style's window a Space icons preview shows: the lower
    /// corner, where the switcher sits.
    static let previewSize = CGSize(width: 260, height: 260)
}
