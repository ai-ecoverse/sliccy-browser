import SwiftUI

/// The floating player's controls, laid out as the system's own player lays
/// them out: closing, returning and Settings at the top, playback in the
/// middle and the timeline along the bottom, each on its own glass.
enum BrowserPictureInPictureControls {
    // MARK: - Types

    /// What the controls ask of the player.
    struct Actions {
        let playPause: () -> Void
        let skip: (TimeInterval) -> Void
        let seek: (TimeInterval) -> Void
        let minimize: () -> Void
        let restore: () -> Void
        let toggleMute: () -> Void
        let settings: () -> Void
        let close: () -> Void
    }

    /// Close, Minimize, Return to Tab, Mute and Settings, in one capsule at the
    /// top's middle. When the player is too narrow for every button, secondary
    /// controls drop in priority order so Close and Return to Tab stay visible.
    struct Top: View {
        // MARK: - Static Variables

        /// How many buttons of the top capsule fit in `width`.
        static func maxButtons(fitting width: CGFloat) -> Int {
            let slot = CrestLayout.minimumHitTarget + CrestSpacing.extraSmall
            return max(0, Int(floor((width - CrestSpacing.extraSmall) / slot)))
        }

        // MARK: - Variables

        let playback: BrowserPictureInPicturePlayback
        let actions: Actions
        let maxButtons: Int

        @Bindable private var preferences = BrowserAppPreferenceStore.shared

        private var extraSlots: Int { max(0, maxButtons - 2) }
        private var showsMute: Bool { playback.canMute && extraSlots >= 1 }
        private var showsMinimize: Bool {
            preferences.pausesVideoOnPictureInPictureClose && extraSlots >= (showsMute ? 2 : 1)
        }
        private var showsSettings: Bool {
            extraSlots >= (showsMute ? 1 : 0) + (showsMinimize ? 1 : 0) + 1
        }

        // MARK: - Initializers

        init(playback: BrowserPictureInPicturePlayback, actions: Actions, maxButtons: Int = 5) {
            self.playback = playback
            self.actions = actions
            self.maxButtons = maxButtons
        }

        // MARK: - Actions - Drawing

        var body: some View {
            HStack(spacing: CrestSpacing.extraSmall) {
                control("Close", symbol: "xmark", action: actions.close)
                if showsMinimize {
                    control("Minimize Picture in Picture", symbol: "minus", action: actions.minimize)
                }
                control("Return to Tab", symbol: "pip.exit", action: actions.restore)
                if showsMute {
                    muteControl
                }
                if showsSettings {
                    control("Picture in Picture Settings", symbol: "gearshape", action: actions.settings)
                }
            }
            .padding(CrestSpacing.extraSmall)
            .crestGlass(in: Capsule())
            .environment(\.colorScheme, .dark)
            .fixedSize()
        }

        private var muteControl: some View {
            let title: LocalizedStringResource = playback.isMuted ? "Unmute" : "Mute"
            return Button(action: actions.toggleMute) {
                Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityLabel(Text(title))
            }
            .buttonStyle(CrestChromeButtonStyle.circle(diameter: CrestLayout.minimumHitTarget))
            .accessibilityValue(playback.isMuted ? Text("Muted") : Text("Unmuted"))
            .help(String(localized: title))
        }
    }

    /// Skip back, play or pause, and skip forward, from left to right whichever
    /// way the interface reads.
    struct Transport: View {
        // MARK: - Static Variables

        private static let playDiameter: CGFloat = 40

        // MARK: - Variables

        let playback: BrowserPictureInPicturePlayback
        let actions: Actions

        var body: some View {
            let playTitle: LocalizedStringResource = playback.isPlaying ? "Pause" : "Play"
            HStack(spacing: CrestSpacing.small) {
                if playback.offersSeeking {
                    control(
                        "Skip Back 10 Seconds", symbol: "gobackward.10",
                        action: { actions.skip(-BrowserPictureInPicturePlayback.skipInterval) })
                }
                control(
                    playTitle,
                    symbol: playback.isPlaying ? "pause.fill" : "play.fill",
                    diameter: Self.playDiameter, action: actions.playPause
                )
                .font(.title2)
                if playback.offersSeeking {
                    control(
                        "Skip Forward 10 Seconds", symbol: "goforward.10",
                        action: { actions.skip(BrowserPictureInPicturePlayback.skipInterval) })
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(CrestSpacing.extraSmall)
            .crestGlass(in: Capsule())
            .environment(\.colorScheme, .dark)
            .fixedSize()
        }
    }

    /// Where the video stands, how long it runs and what remains, with a bar
    /// that moves within it, from left to right whichever way the interface
    /// reads; a live video shows that it is live instead.
    struct Timeline: View {
        // MARK: - Static Variables

        static let height = CrestLayout.minimumHitTarget

        // MARK: - Variables

        let playback: BrowserPictureInPicturePlayback
        let actions: Actions

        @State private var scrubbed: TimeInterval?

        /// Whether the timeline has anything to show: a live video, or one it
        /// can move within.
        static func shows(_ playback: BrowserPictureInPicturePlayback) -> Bool {
            playback.isLive || playback.offersSeeking
        }

        var body: some View {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                content(elapsed: scrubbed ?? playback.elapsed(at: context.date))
            }
            .padding(.horizontal, CrestSpacing.small)
            .frame(height: Self.height)
            .crestGlass(in: Capsule())
            .environment(\.colorScheme, .dark)
        }

        @ViewBuilder
        private func content(elapsed: TimeInterval) -> some View {
            if playback.isLive {
                HStack(spacing: 0) {
                    Label("Live", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption.weight(.semibold))
                    Spacer(minLength: 0)
                }
            } else if let duration = playback.duration, playback.offersSeeking {
                HStack(spacing: CrestSpacing.small) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: CrestSpacing.small) {
                            time(elapsed, of: duration)
                            scrubber(elapsed: elapsed, duration: duration)
                            time(-(duration - elapsed), of: duration)
                        }
                        scrubber(elapsed: elapsed, duration: duration)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }

        private static func spoken(_ seconds: TimeInterval, of duration: TimeInterval) -> String {
            let pattern: Duration.TimeFormatStyle.Pattern = duration >= 3600 ? .hourMinuteSecond : .minuteSecond
            return Duration.seconds(abs(seconds).rounded(.down)).formatted(.time(pattern: pattern))
        }

        private func time(_ seconds: TimeInterval, of duration: TimeInterval) -> some View {
            let text = Self.spoken(seconds, of: duration)
            return Text(verbatim: seconds < 0 ? "-\(text)" : text)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)
        }

        private func scrubber(elapsed: TimeInterval, duration: TimeInterval) -> some View {
            BrowserPictureInPictureScrubber(
                fraction: duration > 0 ? elapsed / duration : 0,
                onScrub: { scrubbed = $0 * duration },
                onRelease: { fraction in
                    scrubbed = nil
                    actions.seek(fraction * duration)
                },
                onEnd: { scrubbed = nil }
            )
            .frame(minWidth: 72)
            .accessibilityElement()
            .accessibilityLabel(Text("Playback Position"))
            .accessibilityValue(Text("\(Self.spoken(elapsed, of: duration)) of \(Self.spoken(duration, of: duration))"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: actions.skip(BrowserPictureInPicturePlayback.skipInterval)
                case .decrement: actions.skip(-BrowserPictureInPicturePlayback.skipInterval)
                @unknown default: break
                }
            }
            .help(String(localized: "Playback Position"))
        }
    }

    // MARK: - Actions - Drawing

    private static func control(
        _ title: LocalizedStringResource,
        symbol: String,
        diameter: CGFloat = CrestLayout.minimumHitTarget,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .accessibilityLabel(Text(title))
        }
        .buttonStyle(CrestChromeButtonStyle.circle(diameter: diameter))
        .help(String(localized: title))
    }
}

/// The timeline's bar: how far the video has played along a thin track, with
/// a handle that a press or drag moves anywhere along it. It follows playback
/// until a drag takes it, and the video moves when the drag lets go; a drag
/// that is cancelled, or a bar that goes, moves nothing.
private struct BrowserPictureInPictureScrubber: View {
    // MARK: - Variables

    let fraction: Double
    let onScrub: (Double) -> Void
    let onRelease: (Double) -> Void
    /// The drag is over, released or cancelled, or the bar went.
    let onEnd: () -> Void

    @GestureState private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let shown = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(CrestOpacity.progressTrack)).frame(height: Self.track)
                Capsule().fill(.white).frame(width: shown * width, height: Self.track)
                Circle()
                    .fill(.white)
                    .frame(width: Self.handle, height: Self.handle)
                    .scaleEffect(isDragging ? 1.25 : 1)
                    .position(x: shown * width, y: geometry.size.height / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDragging) { _, dragging, _ in dragging = true }
                    .onChanged { drag in onScrub(min(max(drag.location.x / width, 0), 1)) }
                    .onEnded { drag in onRelease(min(max(drag.location.x / width, 0), 1)) }
            )
        }
        .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: isDragging)
        .onChange(of: isDragging) { _, dragging in
            if !dragging { onEnd() }
        }
        .onDisappear(perform: onEnd)
    }

    private static let track: CGFloat = 4
    private static let handle: CGFloat = 10
}
