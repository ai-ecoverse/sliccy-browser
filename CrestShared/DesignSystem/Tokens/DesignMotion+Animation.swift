import SwiftUI

/// A core motion as SwiftUI plays it.
extension DesignMotion {
    // MARK: - Variables

    /// The motion's length in seconds, or a spring's visual duration.
    var duration: TimeInterval { Double(durationMilliseconds) / 1000 }

    /// The spring the motion settles on, for Core Animation as well as SwiftUI.
    var spring: Spring {
        guard let bounce else { preconditionFailure("DesignMotion.\(name) has no spring bounce.") }
        return Spring(duration: duration, bounce: bounce)
    }

    var animation: Animation {
        delayMilliseconds.map { animationAfterDelay.delay(Double($0) / 1000) } ?? animationAfterDelay
    }

    /// The motion once its delay is over, for what waits the delay out itself.
    var animationAfterDelay: Animation {
        ease?.animation(duration: duration) ?? .spring(spring)
    }
}

extension DesignMotionEase {
    // MARK: - Actions - Drawing

    func animation(duration: TimeInterval) -> Animation {
        .timingCurve(firstControlX, firstControlY, secondControlX, secondControlY, duration: duration)
    }
}
