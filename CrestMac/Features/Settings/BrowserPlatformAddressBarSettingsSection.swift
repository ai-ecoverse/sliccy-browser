import SwiftUI

/// Where the windows show a page's address, as one preview button for each
/// place: a Crest window with the field in its sidebar,
/// or with the bar along the top of its page card. The choice is this
/// device's, for every Space and window.
struct BrowserPlatformAddressBarSettingsSection: View {
    // MARK: - Variables

    private let appearance = BrowserDeviceAppearanceStore.shared

    var body: some View {
        let placement = CrestSettingValue(
            appearance.binding(appearance.addressBarPlacement) { ChooseAddressBarPlacement(placement: $0) },
            default: DeviceAppearance.default.addressBarPlacement)
        let resettable = CrestResettableSetting(title: "Address bar", isDefault: placement.isDefault) {
            choose(DeviceAppearance.default.addressBarPlacement)
        }
        CrestSettingsGroup("Address bar", settings: [resettable]) {
            HStack(alignment: .top, spacing: BrowserAppearancePreviewMetrics.spacing) {
                ForEach(AddressBarPlacement.all, id: \.self) { candidate in
                    CrestPreviewButton(
                        title: Text(candidate.title), isSelected: candidate == appearance.addressBarPlacement,
                        previewSize: BrowserAppearancePreviewMetrics.previewSize,
                        snapshotKey: AnyHashable([
                            "address-bar", candidate.name, appearance.shownSpaceIcons.name,
                        ])
                    ) {
                        choose(candidate)
                    } preview: {
                        BrowserOnboardingWindowPreview(
                            branding: look.previewBranding, symbol: look.previewSymbol,
                            name: String(localized: "Personal"),
                            spaceIcons: appearance.shownSpaceIcons,
                            companionLook: look,
                            addressBarPlacement: candidate
                        ) {
                            EmptyView()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("address-bar-placement")
        }
    }

    /// The look both previews wear: a house's, as a new Space's is.
    private var look: SetupLook { .heraldic }

    // MARK: - Actions - Choice

    private func choose(_ placement: AddressBarPlacement) {
        appearance.send(ChooseAddressBarPlacement(placement: placement))
    }
}
