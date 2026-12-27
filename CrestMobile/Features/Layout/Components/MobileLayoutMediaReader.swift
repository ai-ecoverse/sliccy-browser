import SwiftUI

/// Tells the window whether something plays, which decides whether its layout
/// keeps room for Now Playing. It draws nothing, so a new song redraws only
/// this.
struct MobileLayoutMediaReader: View {
    // MARK: - Variables

    let isPrivateBrowsing: Bool
    @Binding var playsMedia: Bool

    @Environment(\.browserSidebarWidgetRuntime) private var runtime

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(
                of: MobileLayoutNowPlaying.instance(of: runtime, isPrivateBrowsing: isPrivateBrowsing) != nil,
                initial: true
            ) { _, plays in playsMedia = plays }
    }
}
