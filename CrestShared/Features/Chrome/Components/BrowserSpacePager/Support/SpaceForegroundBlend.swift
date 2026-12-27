import SwiftUI

extension EnvironmentValues {
    @Entry var spaceChromeAccent: Color? = nil
    @Entry var spaceChromeForeground: Color? = nil
    @Entry var spacePagerProgress: SpacePagerProgress? = nil
}

/// Where the Space pager stands among the Spaces, in the order its position
/// runs along, for chrome that blends from one Space to the next with it.
struct SpacePagerProgress: Equatable, Sendable {
    let position: CGFloat
    let order: [UUID]
}

/// Fixed chrome follows visible Space progress without observing it in tab rows.
struct SpaceForegroundBlend: ViewModifier {
    // MARK: - Variables

    let spaces: [SpaceModel]
    let selectedSpaceID: UUID?
    /// Whether descendants read `spacePagerProgress` (only Space switcher dots
    /// do). Leaving this false skips per-frame environment invalidation across
    /// chrome and non-dot switchers during Space slides.
    let publishesProgress: Bool

    @Environment(\.spacePagerPresentation) private var presentation
    @Environment(\.colorScheme) private var colorScheme
    @State private var foreground = SpaceForegroundPresentation()

    /// Each Space's text tone over the window's appearance.
    private var tones: [SpaceForegroundPresentation.Tone] {
        spaces.map { space in
            SpaceForegroundPresentation.Tone(
                id: space.id, white: space.shown.paint.tone(over: colorScheme).readsLight ? 1 : 0)
        }
    }

    /// Each Space's index in the order the pager's position runs along.
    private var arrangement: [Int] {
        guard let order = foreground.order else { return Array(spaces.indices) }
        let indices = order.compactMap { id in spaces.firstIndex { $0.id == id } }
        return indices.count == spaces.count ? indices : Array(spaces.indices)
    }

    // MARK: - Initializers

    init(spaces: [SpaceModel], selectedSpaceID: UUID?, publishesProgress: Bool = false) {
        self.spaces = spaces
        self.selectedSpaceID = selectedSpaceID
        self.publishesProgress = publishesProgress
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let tones = tones
        let accents = spaces.map(\.settings.paint.primary)
        let arrangement = arrangement
        let hasUniformColors =
            tones.dropFirst().allSatisfy { $0.white == tones.first?.white }
            && accents.dropFirst().allSatisfy { $0 == accents.first }
        let needsLiveBlend = publishesProgress || !hasUniformColors
        let restingPosition = CGFloat(tones.firstIndex { $0.id == selectedSpaceID } ?? 0)
        content
            .modifier(
                SpaceForegroundTone(
                    position: needsLiveBlend ? (foreground.position ?? restingPosition) : restingPosition,
                    tones: arrangement.map { tones[$0] }, accents: arrangement.map { accents[$0].color },
                    order: arrangement.map { spaces[$0].id },
                    publishesProgress: publishesProgress)
            )
            .onAppear {
                if needsLiveBlend {
                    foreground.connect(presentation, tones: tones, selectedSpaceID: selectedSpaceID)
                } else {
                    foreground.disconnect()
                }
            }
            .onChange(of: needsLiveBlend) { _, active in
                if active {
                    foreground.connect(presentation, tones: tones, selectedSpaceID: selectedSpaceID)
                } else {
                    foreground.disconnect()
                }
            }
            .onChange(of: tones) { _, _ in
                if needsLiveBlend {
                    foreground.connect(presentation, tones: tones, selectedSpaceID: selectedSpaceID)
                }
            }
            .onChange(of: selectedSpaceID) { _, _ in
                if needsLiveBlend {
                    foreground.connect(presentation, tones: tones, selectedSpaceID: selectedSpaceID)
                }
            }
            .onChange(of: presentation.map(ObjectIdentifier.init)) { _, _ in
                if needsLiveBlend {
                    foreground.connect(presentation, tones: tones, selectedSpaceID: selectedSpaceID)
                }
            }
            .onDisappear { foreground.disconnect() }
    }
}

private struct SpaceForegroundTone: ViewModifier, Animatable {
    nonisolated var position: CGFloat
    let tones: [SpaceForegroundPresentation.Tone]
    let accents: [Color]
    let order: [UUID]
    let publishesProgress: Bool

    nonisolated var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    func body(content: Content) -> some View {
        let foreground = Color(white: SpaceForegroundPresentation.white(at: position, tones: tones))
        content
            .foregroundStyle(foreground)
            .environment(\.spaceChromeForeground, foreground)
            .environment(\.spaceChromeAccent, accent)
            .environment(
                \.spacePagerProgress,
                publishesProgress ? SpacePagerProgress(position: position, order: order) : nil
            )
    }

    private var accent: Color? {
        guard let sample = SpacePagerInterpolation(position: position, count: accents.count) else { return nil }
        return accents[sample.lower].mix(with: accents[sample.upper], by: Double(sample.fraction), in: .device)
    }
}
