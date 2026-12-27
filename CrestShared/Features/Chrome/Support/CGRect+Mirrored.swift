import SwiftUI

/// SwiftUI lays views out from the leading edge, and reports where they stand
/// from the left one. Where the window reads right to left the two differ, so
/// a frame read back has to be turned round before anything is placed by it.
extension CGRect {
    /// The rectangle counted from the other end of a room `width` wide, where
    /// `direction` reads right to left.
    func mirrored(in width: CGFloat, reading direction: LayoutDirection) -> CGRect {
        guard direction == .rightToLeft else { return self }
        return CGRect(x: width - maxX, y: minY, width: self.width, height: height)
    }
}

extension CGPoint {
    /// The point counted from the other end of a room `width` wide, where
    /// `direction` reads right to left.
    func mirrored(in width: CGFloat, reading direction: LayoutDirection) -> CGPoint {
        guard direction == .rightToLeft else { return self }
        return CGPoint(x: width - x, y: y)
    }
}
