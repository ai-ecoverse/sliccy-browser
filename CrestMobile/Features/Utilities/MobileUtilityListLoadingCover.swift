import SwiftUI

/// The cover the Mac lays over a Library list that has waited long enough to
/// notice for its rows, laid over the list on iPhone and iPad: a pale band
/// passing down the list again and again until the rows arrive, when it
/// fades into them. The list says when it has waited that long, so one that
/// is ready at once never flashes the band. The band stands in for the
/// list's spinner, unless Reduce Motion or Reduce Transparency stills it;
/// then the spinner stays, as on the Mac.
struct MobileUtilityListLoadingCover: ViewModifier {
    // MARK: - Static Variables

    /// The band's strength along the strip it is drawn on, which is twice as
    /// tall as the list: clear at both ends, strongest at its middle.
    private static let bandStops: [(location: CGFloat, strength: Double)] = [
        (0, 0), (0.12, 0.10), (0.28, 0.50), (0.41, 0.88), (0.50, 1),
        (0.59, 0.88), (0.72, 0.50), (0.88, 0.10), (1, 0),
    ]

    // MARK: - Variables

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLoading = false

    func body(content: Content) -> some View {
        let showsBand = !reduceMotion && !reduceTransparency
        content
            .environment(\.browserUtilityListLoadingIsCovered, showsBand)
            .onPreferenceChange(BrowserUtilityListLoadingKey.self) { isLoading = $0 }
            .overlay {
                ZStack {
                    if isLoading, showsBand {
                        band
                            .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    }
                }
                .animation(CrestMotion.contentReveal, value: isLoading)
            }
    }

    /// The strip the band lies on, moved from above the list to below it in
    /// each pass, so the band comes in at the top and leaves at the bottom.
    private var band: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            LinearGradient(stops: gradientStops, startPoint: .top, endPoint: .bottom)
                .frame(width: proxy.size.width, height: height * 2)
                .keyframeAnimator(initialValue: CGFloat(-2), repeating: true) { strip, offset in
                    strip.offset(y: offset * height)
                } keyframes: { _ in
                    MoveKeyframe(-2)
                    LinearKeyframe(1, duration: CrestMotion.loadingShimmerTransition, timingCurve: .easeInOut)
                }
        }
        .clipped()
        .allowsHitTesting(false)
        // The band speaks for the list while it runs, in place of the
        // spinner it hides.
        .accessibilityElement()
        .accessibilityLabel(Text("Loading…"))
    }

    /// A pale pass, as over a loading page: faint over dark Space colours,
    /// stronger over light ones.
    private var gradientStops: [Gradient.Stop] {
        let peak = colorScheme == .dark ? 0.065 : 0.5
        return Self.bandStops.map { stop in
            Gradient.Stop(color: CrestBrandPalette.paper.opacity(peak * stop.strength), location: stop.location)
        }
    }
}
