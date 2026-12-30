import SwiftUI

/// The tab's own icon and the peeked site's on iPhone and iPad, which SwiftUI
/// carries past each other in step with the Peek's card, on a clock that runs
/// only while they move.
struct BrowserPlatformTabPeekStage<Own: View, Card: View>: View {
    // MARK: - Variables

    let look: BrowserTabPeekLook
    let size: CGFloat
    let reduceMotion: Bool
    let own: Own
    let card: Card

    /// The start of the last move that has run its course.
    @State private var settledStart: Date?

    // MARK: - Body

    var body: some View {
        let pace = BrowserPeekPace.tabIcon
        let start = look.peek.startedAt
        let settlesAt = look.peek.settlesAt(pace)
        let isSettling = settledStart != start && !pace.snaps && settlesAt > .now
        TimelineView(.animation(minimumInterval: BrowserTransientMotion.frameInterval, paused: !isSettling)) {
            timeline in
            let moment = look.moment(
                at: isSettling ? timeline.date : .distantFuture, pace: pace, reduceMotion: reduceMotion)
            ZStack {
                own.posed(moment.own, size: size)
                card.posed(moment.card, size: size).zIndex(moment.isCardInFront ? 1 : -1)
            }
            // The clock alone moves the icons, whatever animates around them.
            .transaction { $0.animation = nil }
        }
        .task(id: start) {
            do { try await Task.sleep(for: .seconds(max(0, settlesAt.timeIntervalSinceNow))) } catch { return }
            settledStart = start
        }
    }
}
