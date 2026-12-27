import SwiftUI

struct BrowserPictureInPictureSettingsPreview: View {
    // MARK: - Variables

    let previewSpace: SpaceModel?

    private let appearance = BrowserDeviceAppearanceStore.shared

    // MARK: - Actions - Drawing

    var body: some View {
        let frame = appearance.pictureInPictureAppearance
        return RoundedRectangle(cornerRadius: frame.videoCornerRadius, style: .circular)
            .fill(CrestBrandPalette.charcoalComponents.color)
            .overlay {
                Image(systemName: "play.rectangle")
                    .font(.title)
                    .foregroundStyle(CrestBrandPalette.paper)
            }
            .aspectRatio(16.0 / 9, contentMode: .fit)
            .frame(maxWidth: 268)
            .padding(frame.borderWidth)
            .background {
                BrowserWindowAtmosphere(space: previewSpace)
            }
            .clipShape(RoundedRectangle(cornerRadius: frame.cornerRadius, style: .circular))
            .frame(maxWidth: .infinity)
            .padding(.vertical, CrestSpacing.small)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Picture in Picture preview")
    }
}
