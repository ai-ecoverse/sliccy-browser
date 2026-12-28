import CoreGraphics

extension LayoutFrame {
    // MARK: - Initializers

    /// The frame `rect` measures, in the same points.
    init(_ rect: CGRect) {
        self.init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }

    // MARK: - Variables

    /// The frame as the platform draws it.
    var rect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}
