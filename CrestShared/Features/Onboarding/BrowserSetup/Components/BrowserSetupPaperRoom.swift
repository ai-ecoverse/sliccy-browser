import SwiftUI

/// The room setup's window sits in: a sheet of paper in the colors of the
/// look it shows, the Space's Background running as its sidebar's does,
/// softened toward parchment, or slate in the dark, so the window stands
/// forward, under a fine grain. Every choice in setup colors the room as
/// well as the preview.
struct BrowserSetupPaperRoom: View {
    // MARK: - Static Variables

    private static let rooms = CoreAnswerTable<SetupRoom>(capacity: 16)

    // MARK: - Variables

    /// The look the room takes its colors from, or nil before there is one.
    let look: SpaceBranding?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Actions - Drawing

    var body: some View {
        let room = Self.rooms.answer(to: SetupRoom(look: look))
        let tones = colorScheme == .dark ? room.overSlate : room.overParchment
        ZStack {
            Rectangle()
                .fill(tones.style)
            CrestGrain(density: BrowserSetupPaperRoomMetrics.grainDensity)
                .blendMode(.softLight)
                .opacity(BrowserSetupPaperRoomMetrics.grain)
        }
        .animation(CrestMotion.onboardingBackdropChange.unlessReducingMotion(reduceMotion), value: tones)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension SetupRoom: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(look)
    }
}

enum BrowserSetupPaperRoomMetrics {
    static let grain = 0.45
    /// The room's grain is sparser than a sidebar's, as it always drew it
    /// across a whole window.
    static let grainDensity = 1.0 / 60
}
