import Foundation

/// The named colors Crest offers and draws with.
extension BrandColor {
    // MARK: - Static Variables

    // The everyday colors, by the names code reaches for; the core declares
    // each as a tincture.
    static let ink = Tincture.ink.color
    static let indigo = Tincture.indigo.color
    static let ocean = Tincture.ocean.color
    static let sky = Tincture.sky.color
    static let teal = Tincture.teal.color
    static let sage = Tincture.sage.color
    static let gold = Tincture.gold.color
    static let ember = Tincture.ember.color
    static let rose = Tincture.rose.color
    static let sand = Tincture.sand.color
    static let folderDefault = FolderState.defaultColor

    private static let readableTones = CoreAnswerTable<ReadableTone>(capacity: 512)
    private static let markTones = CoreAnswerTable<MarkTone>(capacity: 256)
    private static let nearestHues = CoreAnswerTable<NearestHue>(capacity: 64)

    // MARK: - Variables

    /// The tone that reads best over this one solid color, as the core
    /// measures every Space's text.
    var readableTone: SpaceTextTone { Self.readableTones.answer(to: ReadableTone(over: self)) }

    /// The tone a glyph or a count reads in over this color, the one solid
    /// color of its tile or badge, as the core measures it.
    var markTone: SpaceTextTone { Self.markTones.answer(to: MarkTone(over: self)) }

    /// The name of the spectrum's hue the color lies nearest, as VoiceOver
    /// says it, or Gray for one with no hue to speak of.
    var hueTitle: LocalizedStringResource {
        Self.nearestHues.answer(to: NearestHue(color: self)).hue?.title ?? ColorEditorLabel.gray.text
    }

    // MARK: - Initializers

    /// An opaque color, each component kept within 0 through 1.
    init(red: Double, green: Double, blue: Double) {
        self.init(clampingRed: red, green: green, blue: blue, alpha: 1)
    }

    /// A color as a color picker or the system gives it, each component kept
    /// within 0 through 1.
    init(clampingRed red: Double, green: Double, blue: Double, alpha: Double) {
        self.init(red: Self.unit(red), green: Self.unit(green), blue: Self.unit(blue), alpha: Self.unit(alpha))
    }

    // MARK: - Actions - Comparing

    /// Whether two colors look the same, allowing for rounding.
    func matches(_ other: BrandColor) -> Bool {
        abs(red - other.red) < Self.matchTolerance && abs(green - other.green) < Self.matchTolerance
            && abs(blue - other.blue) < Self.matchTolerance
    }

    /// The named tincture this color is, if it is one.
    var tincture: Tincture? {
        Tincture.all.first { $0.color.matches(self) }
    }

    // MARK: - Actions - Components

    private static func unit(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : 0
    }
}

extension ReadableTone: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(over)
    }
}

extension MarkTone: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(over)
    }
}

extension NearestHue: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(color)
    }
}

extension BrandColor: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(red)
        hasher.combine(green)
        hasher.combine(blue)
        hasher.combine(alpha)
    }
}

/// A color as an older release kept it in the device's appearance settings: its components,
/// opaque unless it says.
extension BrandColor: Decodable {
    private enum CodingKeys: String, CodingKey {
        case red
        case green
        case blue
        case alpha
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            clampingRed: try container.decode(Double.self, forKey: .red),
            green: try container.decode(Double.self, forKey: .green),
            blue: try container.decode(Double.self, forKey: .blue),
            alpha: try container.decodeIfPresent(Double.self, forKey: .alpha) ?? 1)
    }
}
