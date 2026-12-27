import CoreGraphics
import Foundation
import ImageIO

/// A tab's picture decoded for a card, no larger than the card draws it.
/// Decoding takes a while, so it happens away from the main thread; see
/// `BrowserTabPictures.picture(for:width:)`.
final class BrowserTabPictureImage: Sendable {
    // MARK: - Static Variables

    /// How tall the part of the picture is that tells whether the top of the
    /// page is dark, as a share of the picture's width.
    private static let topShare: CGFloat = 0.06
    /// How bright, from 0 to 1, the top of a page is where it stops being dark.
    private static let brightestDark: CGFloat = 0.5

    // MARK: - Variables

    let image: CGImage
    /// When the page was pictured, which tells one picture of a tab from the next.
    let takenAt: Date
    /// The width the picture was decoded for, in points.
    let width: CGFloat
    /// Whether the top of the page is dark, so what lies above the picture
    /// can match it.
    let topIsDark: Bool

    /// Height over width.
    var aspectRatio: CGFloat { CGFloat(image.height) / CGFloat(image.width) }
    /// How much memory the pixels take.
    var byteCount: Int { image.bytesPerRow * image.height }

    // MARK: - Initializers

    /// Decodes `picture` to draw `width` points wide, or at its own size where
    /// that is less. A picture holds as many pixels for each point as the
    /// screen it was taken on, so this one does too. Nil when the data is no
    /// picture.
    init?(decoding picture: BrowserTabPicture, width: CGFloat) {
        guard let source = CGImageSourceCreateWithData(picture.data as CFData, nil),
            let size = BrowserTabPicture.pixelSize(of: source)
        else { return nil }
        let share = min(width / BrowserTabPictures.width, 1)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int((max(size.width, size.height) * share).rounded(.up)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        self.image = image
        self.width = width
        takenAt = picture.takenAt
        topIsDark = Self.isDark(topOf: image)
    }

    // MARK: - Actions - Reading

    /// Whether the top of `image` is dark, by how bright it is on average.
    private static func isDark(topOf image: CGImage) -> Bool {
        let strip = CGRect(x: 0, y: 0, width: image.width, height: max(Int(CGFloat(image.width) * topShare), 1))
        guard let top = image.cropping(to: strip),
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return false }
        context.interpolationQuality = .high
        context.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let brightness = context.data?.load(as: UInt8.self) else { return false }
        return CGFloat(brightness) / CGFloat(UInt8.max) < brightestDark
    }
}
