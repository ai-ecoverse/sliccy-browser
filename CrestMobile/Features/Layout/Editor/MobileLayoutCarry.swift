import SwiftUI
import UIKit

// visionOS has no UIKit gesture representable; `MobileLayoutVisionCarry.swift`
// carries there.
#if !os(visionOS)
    /// A finger that carries something: from where it came down, wherever it goes,
    /// until it lets go. The scroll view it may lie in waits for it, and a tap
    /// stays a tap. Points are the window's, as the system reports them.
    struct MobileLayoutCarry: UIGestureRecognizerRepresentable {
        // MARK: - Types

        @MainActor
        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            // MARK: - Variables

            /// Where the finger came down, in the recognizer's view. What the
            /// recognizer says it moved leaves out the way it took to begin.
            private(set) var start: CGPoint?

            // MARK: - Actions - Recognizing

            func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
                if recognizer.numberOfTouches == 0 { start = touch.location(in: recognizer.view) }
                return true
            }

            func gestureRecognizer(
                _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
            ) -> Bool {
                other is UIPanGestureRecognizer
            }
        }

        // MARK: - Variables

        /// The finger moved far enough to carry what lies where it came down.
        let lift: (CGPoint) -> Void
        let move: (CGPoint) -> Void
        let drop: () -> Void
        /// The system took the finger away.
        let cancel: () -> Void

        // MARK: - Actions - Recognizing

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
            Coordinator()
        }

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let recognizer = UIPanGestureRecognizer()
            recognizer.maximumNumberOfTouches = 1
            recognizer.delegate = context.coordinator
            return recognizer
        }

        func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
            let point = context.converter.location(in: .global)
            switch recognizer.state {
            case .began:
                let reached = recognizer.location(in: recognizer.view)
                let start = context.coordinator.start ?? reached
                lift(CGPoint(x: point.x - reached.x + start.x, y: point.y - reached.y + start.y))
                move(point)
            case .changed: move(point)
            case .ended: drop()
            case .cancelled, .failed: cancel()
            default: break
            }
        }
    }
#endif
