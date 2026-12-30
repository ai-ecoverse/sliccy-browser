import SwiftUI

/// The touch sidebar's vertical-scroll affordance: a quiet bar of its own
/// while the list moves, in place of the system's. Its geometry updates are
/// observed only by the indicator, never the tab rows.
struct SidebarScrollAffordance: ViewModifier {
    @State private var activity = SidebarScrollActivity()

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: SidebarScrollMetrics.self) { geometry in
                SidebarScrollMetrics(
                    offset: geometry.contentOffset.y + geometry.contentInsets.top,
                    contentHeight: geometry.contentSize.height,
                    viewportHeight: geometry.containerSize.height)
            } action: { _, metrics in
                activity.update(metrics)
            }
            .onScrollPhaseChange { _, phase in
                activity.setScrolling(phase != .idle)
            }
            .overlay { SidebarScrollIndicatorBar(activity: activity) }
            .onDisappear { activity.reset() }
    }
}

private struct SidebarScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 0
    /// The height of what shows, which leaves out the insets.
    var viewportHeight: CGFloat = 0
    var maximumOffset: CGFloat { max(0, contentHeight - viewportHeight) }
}

@MainActor
@Observable
private final class SidebarScrollActivity {
    /// How long the indicator stays once scrolling stops.
    private static let indicatorIdleDelay = Duration.milliseconds(DesignMotion.sidebarScrollIdleMilliseconds)

    /// Kept outside `@Observable`, so only the bar, which reads `barMetrics`,
    /// follows the list on every scroll frame.
    @ObservationIgnored private(set) var metrics = SidebarScrollMetrics()
    private(set) var barMetrics = SidebarScrollMetrics()
    private(set) var showsIndicator = false
    @ObservationIgnored private var isScrolling = false
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var idleDeadline: ContinuousClock.Instant?

    func update(_ value: SidebarScrollMetrics) {
        let moved =
            abs(value.offset - metrics.offset) > 0.5
            && value.viewportHeight == metrics.viewportHeight && value.contentHeight == metrics.contentHeight
        metrics = value
        barMetrics = value
        // Discrete mouse wheels and programmatic drag autoscrolling may move
        // without a native gesture phase. They use the same idle deadline.
        if moved {
            if !showsIndicator { showsIndicator = true }
            if !isScrolling { scheduleIdle() }
        }
    }

    func setScrolling(_ scrolling: Bool) {
        isScrolling = scrolling
        if scrolling {
            idleTask?.cancel()
            idleTask = nil
            idleDeadline = nil
            if !showsIndicator { showsIndicator = true }
        } else {
            scheduleIdle()
        }
    }

    func reset() {
        idleTask?.cancel()
        idleTask = nil
        idleDeadline = nil
        isScrolling = false
        if showsIndicator { showsIndicator = false }
    }

    private func scheduleIdle() {
        idleDeadline = .now + Self.indicatorIdleDelay
        guard idleTask == nil else { return }
        idleTask = Task { [weak self] in
            while let self, let deadline = self.idleDeadline {
                let remaining = ContinuousClock.now.duration(to: deadline)
                guard remaining > .zero else { break }
                do { try await Task.sleep(for: remaining) } catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            self.idleTask = nil
            self.idleDeadline = nil
            if self.showsIndicator { self.showsIndicator = false }
        }
    }
}

/// Draws the scroll bar in its own leaf, so only it follows the list's offset
/// on every scroll frame.
private struct SidebarScrollIndicatorBar: View {
    /// How strongly the bar draws.
    private static let opacity = 0.45

    let activity: SidebarScrollActivity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let track = max(0, geometry.size.height - 8)
            let metrics = activity.barMetrics
            let height = min(track, max(24, track * metrics.viewportHeight / max(1, metrics.contentHeight)))
            let fraction = min(1, max(0, metrics.offset / max(1, metrics.maximumOffset)))
            Capsule()
                .fill(.primary.opacity(Self.opacity))
                .frame(width: 3, height: height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 3)
                .offset(y: 4 + (track - height) * fraction)
                .opacity(activity.showsIndicator && metrics.maximumOffset > 1 ? 1 : 0)
                .animation(
                    CrestMotion.sidebarScrollBubble.unlessReducingMotion(reduceMotion), value: activity.showsIndicator
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
