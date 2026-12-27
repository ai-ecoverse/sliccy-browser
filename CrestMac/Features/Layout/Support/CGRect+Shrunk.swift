import CoreGraphics

extension CGRect {
    /// The rect drawn in by `distance` at every edge, and empty about its
    /// middle where it has no room for that: never null, as `insetBy` makes
    /// one, whose edges lie nowhere a layer can be put.
    func shrunk(by distance: CGFloat) -> CGRect {
        let across = min(distance, width / 2)
        let down = min(distance, height / 2)
        return CGRect(x: minX + across, y: minY + down, width: width - 2 * across, height: height - 2 * down)
    }
}
