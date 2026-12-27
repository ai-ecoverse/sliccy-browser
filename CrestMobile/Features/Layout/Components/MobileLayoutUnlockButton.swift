import SwiftUI

/// What stands for the tabs of a locked Space in a bar or a rail, which shows
/// neither their titles nor their icons: the way to unlock it.
struct MobileLayoutUnlockButton: View {
    // MARK: - Variables

    let space: SpaceModel
    let showsTitle: Bool
    let context: MobileLayoutPieceContext

    var body: some View {
        Button("Unlock", systemImage: "lock.open.fill") {
            Task { _ = await context.spaceAccess.unlock(space) }
        }
        .labelStyle(MobileLayoutUnlockLabelStyle(showsTitle: showsTitle))
        .font(CrestTypography.controlTitle)
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: showsTitle ? nil : MobileLayoutButtonLook.size, cornerRadius: CrestRadius.control,
                showsRestingFill: true)
        )
        .disabled(context.spaceAccess.isAuthenticating(space.identity))
        .accessibilityLabel("Unlock \(space.settings.name)")
    }
}

private struct MobileLayoutUnlockLabelStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: CrestSpacing.small) {
            configuration.icon
            if showsTitle { configuration.title }
        }
        .padding(.horizontal, showsTitle ? CrestSpacing.medium : 0)
        .frame(height: MobileLayoutTabChip.height)
    }
}
