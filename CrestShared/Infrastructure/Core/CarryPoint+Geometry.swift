import CoreGraphics

extension CarryPoint {
    // MARK: - Initializers

    /// The point `point` stands at, in the same points.
    init(_ point: CGPoint) {
        self.init(x: point.x, y: point.y)
    }
}
