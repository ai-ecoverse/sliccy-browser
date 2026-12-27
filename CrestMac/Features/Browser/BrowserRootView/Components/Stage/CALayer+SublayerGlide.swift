import QuartzCore
import SwiftUI

extension CALayer {
    private static let sublayerGlideKey = "sublayer-glide"

    /// Shows the layer's sublayers `offset` from where they lie, past any
    /// glide still under way, and glides them back along `spring`, sampled
    /// each `step`, which the render server plays at the display's full
    /// rate. A glide that `waitsForFrame` begins with the frame that first
    /// shows it, so a main thread busy until then delays it rather than
    /// skipping its start.
    @MainActor
    func glideSublayers(from offset: CGSize, along spring: Spring, step: TimeInterval, waitsForFrame: Bool = false) {
        let shown = presentation()?.sublayerTransform
        let start = CGSize(width: offset.width + (shown?.m41 ?? 0), height: offset.height + (shown?.m42 ?? 0))
        let move = { (elapsed: TimeInterval) -> Any in
            let left = 1 - spring.value(target: CGFloat(1), time: elapsed)
            return NSValue(caTransform3D: CATransform3DMakeTranslation(start.width * left, start.height * left, 0))
        }
        let time = CACurrentMediaTime()
        let glide =
            waitsForFrame
            ? BrowserStagePiece.motion(
                "sublayerTransform", on: self, lasting: spring.settlingDuration, step: step, value: move)
            : BrowserStagePiece.keyframes(
                keyPath: "sublayerTransform", from: time, to: time + spring.settlingDuration, step: step, on: self
            ) { move($0 - time) }
        sublayerTransform = CATransform3DIdentity
        add(glide, forKey: Self.sublayerGlideKey)
    }

    /// Ends a glide of the layer's sublayers where they lie.
    func settleSublayerGlide() {
        removeAnimation(forKey: Self.sublayerGlideKey)
    }
}
