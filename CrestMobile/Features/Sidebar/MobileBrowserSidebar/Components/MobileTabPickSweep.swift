import SwiftUI
import UIKit

// visionOS has no UIKit gesture representable, so rows are picked there one by
// one.
#if !os(visionOS)
    /// A finger drawn down the circles of a list that picks: every row it passes
    /// is picked, or let go of when the row it began on was. It begins only in the
    /// lane the circles stand in, on a row and going more down than across, so a
    /// scroll, a Space swipe and a hold that lifts a row all keep theirs.
    struct MobileTabPickSweep: UIGestureRecognizerRepresentable {
        // MARK: - Types

        /// One sweep's state, from the touch that begins it to the one that ends it.
        @MainActor
        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            // MARK: - Variables

            fileprivate var sweep: MobileTabPickSweep
            private let converter: CoordinateSpaceConverter
            private let feedback = UISelectionFeedbackGenerator()
            private var picks: BrowserSidebarPickSweep?
            private var reached: BrowserSelectionItemID?

            // MARK: - Initializers

            fileprivate init(sweep: MobileTabPickSweep, converter: CoordinateSpaceConverter) {
                self.sweep = sweep
                self.converter = converter
            }

            // MARK: - Actions - Recognizing

            func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
                guard let pan = recognizer as? UIPanGestureRecognizer, let view = pan.view else { return false }
                let velocity = pan.velocity(in: view)
                guard abs(velocity.y) > abs(velocity.x) else { return false }
                // Where the finger came down, before it moved far enough to begin.
                let moved = pan.translation(in: view)
                guard sweep.holdsLane(at: converter.localLocation.x - moved.x) else { return false }
                let point = converter.location(in: BrowserSidebarReorderSpace.globalSpace)
                picks = sweep.picks(from: CGPoint(x: point.x - moved.x, y: point.y - moved.y))
                return picks != nil
            }

            /// The list's own scroll, and the strip's swipe between Spaces, wait
            /// for the sweep to say it is not one.
            func gestureRecognizer(
                _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
            ) -> Bool {
                other is UIPanGestureRecognizer
            }

            /// The row's own touch goes on beside the sweep, which keeps it from
            /// acting.
            func gestureRecognizer(
                _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
            ) -> Bool {
                !(other is UIPanGestureRecognizer)
            }

            // MARK: - Actions - Picking

            /// Picks as far as the row under the finger. Between rows, and past the
            /// list's ends, the last one stands.
            fileprivate func advance() {
                sweep.reorderState.suppressActivation()
                let point = converter.location(in: BrowserSidebarReorderSpace.globalSpace)
                guard let item = sweep.item(at: point), item != reached else { return }
                reached = item
                let selection = sweep.list.browser.tabMultiSelection
                let revision = selection.interactionRevision
                picks?.reach(item)
                if selection.interactionRevision != revision { feedback.selectionChanged() }
            }

            fileprivate func finish() {
                sweep.reorderState.suppressActivation()
                picks = nil
                reached = nil
            }
        }

        // MARK: - Static Variables

        /// How far in from the list's trailing edge a sweep begins: the circles'
        /// touch targets and the room beside them.
        private static let laneWidth: CGFloat = 60

        // MARK: - Variables

        let list: BrowserSidebarListContext
        let reorderState: BrowserSidebarReorderState
        /// Where the list scrolls, which tells its rows from those of another list
        /// of the same Space, as the one under a floating sidebar is.
        let scrollRegionID: UUID
        /// How wide the list stands.
        let width: CGFloat
        let layoutDirection: LayoutDirection
        /// Whether the list picks now. Out of the mode nothing waits for a sweep.
        let isEnabled: Bool

        // MARK: - Actions - Recognizing

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
            Coordinator(sweep: self, converter: converter)
        }

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let recognizer = UIPanGestureRecognizer()
            recognizer.maximumNumberOfTouches = 1
            recognizer.delegate = context.coordinator
            recognizer.isEnabled = isEnabled
            return recognizer
        }

        func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
            context.coordinator.sweep = self
            if recognizer.isEnabled != isEnabled { recognizer.isEnabled = isEnabled }
        }

        func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
            switch recognizer.state {
            case .began, .changed: context.coordinator.advance()
            case .ended, .cancelled, .failed: context.coordinator.finish()
            default: break
            }
        }

        // MARK: - Actions - Finding

        /// Whether `x`, from the list's left edge, lies in the circles' lane.
        fileprivate func holdsLane(at x: CGFloat) -> Bool {
            layoutDirection == .rightToLeft ? x <= Self.laneWidth : x >= width - Self.laneWidth
        }

        /// The row at `point`, in the window.
        fileprivate func item(at point: CGPoint) -> BrowserSelectionItemID? {
            reorderState.geometry.selectionItem(at: point, in: list.assignment, scrollRegionID: scrollRegionID)
        }

        /// The picks a sweep from `point` makes, or nil with no row there, or with
        /// a row already in hand.
        fileprivate func picks(from point: CGPoint) -> BrowserSidebarPickSweep? {
            guard isEnabled, !reorderState.hasLiftInFlight, let item = item(at: point) else { return nil }
            return BrowserSidebarPickSweep(from: item, in: list)
        }
    }
#endif
