import SwiftUI

struct BrowserWindowAtmosphere: View {
    // MARK: - Variables

    /// The Space the window shows, or nil for none.
    let space: SpaceModel?

    var body: some View {
        ZStack {
            CrestColor.windowBackground
            if let space {
                BrowserSpaceBannerBackground(look: space.shown)
            }
        }
        .accessibilityHidden(true)
    }
}
