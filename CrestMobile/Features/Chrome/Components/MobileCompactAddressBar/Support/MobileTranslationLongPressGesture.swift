import SwiftUI
import UIKit

#if os(visionOS)
    /// visionOS has no UIKit gesture representable, and its menus open on a
    /// tap, so SwiftUI's own long press starts translation.
    struct MobileTranslationLongPressGesture: Gesture {
        let action: @MainActor () -> Void

        var body: some Gesture {
            LongPressGesture(minimumDuration: CrestMotion.longPressRecognitionDelay)
                .onEnded { _ in MainActor.assumeIsolated { action() } }
        }
    }
#else
    struct MobileTranslationLongPressGesture: UIGestureRecognizerRepresentable {
        let action: @MainActor () -> Void

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

        func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
            let gesture = UILongPressGestureRecognizer()
            gesture.minimumPressDuration = CrestMotion.longPressRecognitionDelay
            gesture.cancelsTouchesInView = true
            gesture.delegate = context.coordinator
            return gesture
        }

        func handleUIGestureRecognizerAction(_ gesture: UILongPressGestureRecognizer, context: Context) {
            if gesture.state == .began { action() }
        }

        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
            ) -> Bool {
                // The menu's own hold gesture must wait for this shortcut to
                // fail, otherwise UIKit opens its menu while translation starts.
                true
            }
        }
    }
#endif
