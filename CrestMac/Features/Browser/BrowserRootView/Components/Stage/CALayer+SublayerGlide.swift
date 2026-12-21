import QuartzCore
import SwiftUI

extension CALayer {
    private static let sublayerGlideKey = "sublayer-glide"

    /// Shows the layer's sublayers `offset` from where they lie, past any
    /// glide still under way, and glides them back along `spring`, sampled
    /// each `step`, which the render server plays at the display's full
    /// rate.
    @MainActor
    func glideSublayers(from offset: CGSize, along spring: Spring, step: TimeInterval) {
        let shown = presentation()?.sublayerTransform
        let start = CGSize(width: offset.width + (shown?.m41 ?? 0), height: offset.height + (shown?.m42 ?? 0))
        let time = CACurrentMediaTime()
        let glide = BrowserStagePiece.keyframes(
            keyPath: "sublayerTransform", from: time, to: time + spring.settlingDuration, step: step, on: self
        ) {
            let left = 1 - spring.value(target: CGFloat(1), time: $0 - time)
            return NSValue(caTransform3D: CATransform3DMakeTranslation(start.width * left, start.height * left, 0))
        }
        sublayerTransform = CATransform3DIdentity
        add(glide, forKey: Self.sublayerGlideKey)
    }

    /// Ends a glide of the layer's sublayers where they lie.
    func settleSublayerGlide() {
        removeAnimation(forKey: Self.sublayerGlideKey)
    }
}
