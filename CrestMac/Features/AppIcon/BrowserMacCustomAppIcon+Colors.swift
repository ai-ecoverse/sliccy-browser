import Foundation

/// The custom icon as a person picks it: three colors, the banners' from the
/// top down, which the core fits to both of Crest's tiles.
extension BrowserMacCustomAppIcon {
    // MARK: - Static Variables

    /// The icon a person starts from: Crest's own banners.
    static let starting = BrowserMacCustomAppIcon(colors: [])

    /// The fitted icons last asked for, so the preview and the Dock ask once
    /// for the same colors while a person drags one.
    private static let fittedIcons = CoreAnswerTable<CustomAppIcon>(capacity: 16)

    // MARK: - Variables

    /// The banners' colors as picked, top to bottom.
    var colors: [BrandColor] {
        [picked.top, picked.middle, picked.bottom].map {
            BrandColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: 1)
        }
    }

    // MARK: - Initializers

    /// The icon whose banners wear the first three of `colors` from the top
    /// down, or Crest's own banners without three.
    init(colors: [BrandColor]) {
        self.init(Self.fittedIcons.answer(to: CustomAppIcon(banners: colors)))
    }

    /// The icon in the core's `colors`.
    private init(_ colors: CustomAppIconColors) {
        self.init(picked: Self.face(colors.picked), light: Self.face(colors.light), dark: Self.face(colors.dark))
    }

    // MARK: - Actions - Shuffling

    /// A fresh icon, whose top banner is never the one this icon has. A core
    /// that cannot answer keeps the icon as it is.
    func shuffled() -> BrowserMacCustomAppIcon {
        let question = ShuffledAppIcon(top: colors[0], seed: Int(Int32.random(in: 0...Int32.max)))
        guard let shuffled = try? CrestCore.answer(question) else { return self }
        return Self(shuffled)
    }

    // MARK: - Actions - Colors

    /// `colors` as the banners keep them, top to bottom.
    private static func face(_ colors: [BrandColor]) -> Face {
        let swatches = colors.map { Swatch(red: $0.red, green: $0.green, blue: $0.blue) }
        return Face(top: swatches[0], middle: swatches[1], bottom: swatches[2])
    }
}

extension CustomAppIcon: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(banners)
    }
}
