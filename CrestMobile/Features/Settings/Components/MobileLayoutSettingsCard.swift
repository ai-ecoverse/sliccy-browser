import SwiftUI

/// One of the device's layouts in its settings: a picture with its name under
/// it, which opens the layout's editor. Where the window doesn't draw the
/// layout, it says what to do first instead.
struct MobileLayoutSettingsCard<Picture: View>: View {
    // MARK: - Static Variables

    /// As wide as the pictures in the wide window's editor get.
    private static var pictureWidth: CGFloat { 124 }
    /// The picture's own corners, which its ring follows.
    private static var radius: CGFloat { CrestSelectableCardDensity.miniature.cornerRadius ?? CrestRadius.control }

    // MARK: - Variables

    let name: LocalizedStringResource
    /// What has the window draw the layout, or nil where it does.
    let way: LocalizedStringResource?
    /// Whether a ring tells the layout from the device's other one.
    let isSelected: Bool
    let customize: () -> Void
    @ViewBuilder let picture: Picture

    @Environment(\.isEnabled) private var isEnabled

    /// What pressing the picture does, or what to do first.
    private var about: LocalizedStringResource { way ?? "Customize" }

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: CrestSpacing.small) {
            CrestSelectableCard(
                isSelected: isSelected, accessibilityLabel: Text(name), density: .miniature, action: customize
            ) {
                picture
                    .frame(maxWidth: Self.pictureWidth)
                    .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
            }
            .accessibilityHint(Text(about))
            // The picture already says both.
            VStack(spacing: CrestSpacing.extraExtraSmall) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                Text(about)
                    .font(.footnote.weight(isEnabled ? .semibold : .regular))
                    .foregroundStyle(isEnabled ? CrestBrandTheme.accentText : .secondary)
            }
            .multilineTextAlignment(.center)
            .contentShape(.rect)
            .onTapGesture { if isEnabled { customize() } }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
}
