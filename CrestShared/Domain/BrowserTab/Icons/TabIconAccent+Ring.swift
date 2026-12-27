import Foundation

extension TabIconAccent {
    // MARK: - Static Variables

    private static let rings = CoreAnswerTable<FaviconColors>(capacity: 128)

    // MARK: - Variables

    /// This color where the core finds it distinctive enough, as the theme a
    /// page declares, to stand for the tab in place of its icon's own color.
    var ring: TabIconAccent? {
        Self.rings.answer(to: FaviconColors(rgbaPixels: Data(), width: 0, height: 0, siteTheme: self)).ring
    }

    // MARK: - Initializers

    /// A color as the system gives it, each component kept within 0 through 1.
    init(clampingRed red: Double, green: Double, blue: Double) {
        self.init(red: min(max(red, 0), 1), green: min(max(green, 0), 1), blue: min(max(blue, 0), 1))
    }
}

extension TabIconAccent: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(red)
        hasher.combine(green)
        hasher.combine(blue)
    }
}

extension FaviconColors: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(rgbaPixels)
        hasher.combine(siteTheme)
    }
}
