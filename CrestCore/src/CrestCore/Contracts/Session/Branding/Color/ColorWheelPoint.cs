namespace CrestCore.Contracts;

/// A color as the color wheel reads it, as the Mac's `CrestColorWheelPoint`: its hue, the angle
/// round the wheel from red as a turn from 0 up to 1; its vibrancy, how far out from the gray center it
/// sits, 1 at the rim; and its lightness, from 0 for black to 1 for white. These are its HSL hue,
/// saturation and lightness, so a color read here comes back exactly. Where a point lies on the drawn
/// wheel is each platform's own.
internal readonly record struct ColorWheelPoint {
    #region Static Variables

    /// The vibrancy added to both sides of an orbit's reach, so a moved color at the wheel's center
    /// still carries the others in and out smoothly rather than multiplying their distance by nothing.
    private const double VibrancyRoom = 0.02;

    /// How far apart a color's channels must be for it to have a hue. Closer, their difference is only
    /// rounding, as in the grays the harmony adds, and it reads as gray.
    private const double GraySpread = 1e-9;

    #endregion

    #region Variables

    internal double Hue { get; }
    internal double Vibrancy { get; }
    internal double Lightness { get; }

    /// The color itself.
    internal BrandColor Color {
        get {
            double chroma = (1 - Math.Abs(2 * Lightness - 1)) * Vibrancy;
            double sector = Hue * 6;
            double second = chroma * (1 - Math.Abs(sector % 2 - 1));
            double match = Lightness - chroma / 2;
            var (red, green, blue) = ((int)sector % 6) switch {
                0 => (chroma, second, 0.0),
                1 => (second, chroma, 0.0),
                2 => (0.0, chroma, second),
                3 => (0.0, second, chroma),
                4 => (second, 0.0, chroma),
                _ => (chroma, 0.0, second)
            };
            return BrandColor.Clamping(red + match, green + match, blue + match);
        }
    }

    #endregion

    #region Constructors

    /// The point at `hue`, turned into 0 up to 1, with `vibrancy` and `lightness` held within 0 through 1.
    private ColorWheelPoint(double hue, double vibrancy, double lightness) {
        double turned = hue % 1;
        Hue = turned < 0 ? turned + 1 : turned;
        Vibrancy = Math.Min(Math.Max(vibrancy, 0), 1);
        Lightness = Math.Min(Math.Max(lightness, 0), 1);
    }

    /// `color` as the wheel reads it.
    internal ColorWheelPoint(BrandColor color) {
        ArgumentNullException.ThrowIfNull(color);
        double high = Math.Max(Math.Max(color.Red, color.Green), color.Blue);
        double low = Math.Min(Math.Min(color.Red, color.Green), color.Blue);
        double spread = high - low;
        double lightness = (high + low) / 2;
        double room = 1 - Math.Abs(2 * lightness - 1);
        this = new(spread > GraySpread ? HueOf(color, high, spread) / 6 : 0, room > 0 ? spread / room : 0, lightness);
    }

    #endregion

    #region Actions - Reading

    /// The hue of a color whose brightest channel is `high`, in sixths of a turn.
    private static double HueOf(BrandColor color, double high, double spread) {
        if (high.Equals(color.Red)) return (color.Green - color.Blue) / spread;
        return high.Equals(color.Green) ? (color.Blue - color.Red) / spread + 2 : (color.Red - color.Green) / spread + 4;
    }

    #endregion

    #region Actions - Turning

    /// This color as a linked gradient carries it when another of its colors moves from `from` to
    /// `to`: turned round the wheel's center by the same angle, drawn in or out in proportion, and
    /// lightened or darkened by the same step, never past the rim.
    internal ColorWheelPoint Orbiting(ColorWheelPoint from, ColorWheelPoint to) {
        double reach = (to.Vibrancy + VibrancyRoom) / (from.Vibrancy + VibrancyRoom);
        return new(Hue + to.Hue - from.Hue, (Vibrancy + VibrancyRoom) * reach - VibrancyRoom, Lightness + to.Lightness - from.Lightness);
    }

    #endregion
}
