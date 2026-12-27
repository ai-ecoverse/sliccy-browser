import SwiftUI

/// A slider under More Customization: the core's number it moves, which names
/// it and words its ends, and where a look holds that number, so the thumb and
/// its readout follow the pointer without a question to the core.
@MainActor
struct BrowserCrestStudioLookSlider {
    // MARK: - Static Variables

    /// Every slider, in the order the core lists its numbers.
    static let all = [
        BrowserCrestStudioLookSlider(number: .strength, path: \.bannerStrength),
        BrowserCrestStudioLookSlider(number: .fade, path: \.readabilityFade),
        BrowserCrestStudioLookSlider(number: .folderColors, path: \.folderColorIntensity),
        BrowserCrestStudioLookSlider(number: .texture, path: \.textureStrength),
    ]

    // MARK: - Variables

    let number: LookNumber
    let path: KeyPath<SpaceBranding, Double>

    var title: LocalizedStringKey { LocalizedStringKey(number.title.key) }

    /// The core's words for the ends that have one, else a percentage.
    var readout: CrestSettingSliderReadout {
        guard let none = number.noneTitle, let full = number.fullTitle else { return .percent }
        return .percent(zero: none, full: full)
    }
}
