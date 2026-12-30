import Foundation

extension BrowserFaviconPaletteLoader {
    /// The loader every page shares, which decodes a favicon through ImageIO
    /// and asks the core for its colors off the main actor.
    static let shared = BrowserFaviconPaletteLoader { data in
        await Task.detached(priority: .utility) {
            FaviconColors(imageData: data).flatMap { try? CrestCore.answer($0) }
        }.value
    }
}
