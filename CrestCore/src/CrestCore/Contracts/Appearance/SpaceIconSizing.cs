namespace CrestCore.Contracts;

/// How the Space switcher sizes its Spaces: fitted to the strip it stands in,
/// or at the scale the person set. The device store spells a sizing as its `Name`, so a name
/// never changes, and a sizing travels as its index in `All`, so `All` is
/// append-only.
public sealed class SpaceIconSizing {
    #region Static Variables

    public static readonly SpaceIconSizing Automatic = new(name: "automatic", title: "Fit", fitsStrip: true);
    public static readonly SpaceIconSizing Manual = new(name: "manual", title: "Fixed Size", fitsStrip: false);

    public static IReadOnlyList<SpaceIconSizing> All { get; } = [Automatic, Manual];

    /// The least fitting narrows Spaces to, half their usual size; past it
    /// they scroll instead.
    private const double FittingFloor = 0.5;

    #endregion

    #region Variables

    public string Name { get; }

    /// What the sizing is called where the layout editor offers it.
    [Localized]
    public string Title { get; }

    /// Whether the switcher works its scale out from the strip's width,
    /// rather than keeping the Space icon scale the person set.
    public bool FitsStrip { get; }

    #endregion

    #region Constructors

    private SpaceIconSizing(string name, string title, bool fitsStrip) {
        Name = name;
        Title = title;
        FitsStrip = fitsStrip;
    }

    #endregion

    #region Actions - Sizing

    /// The scales Spaces may be drawn at, largest first, where the person
    /// set `chosen`: fitting the strip, each of the Space icon scale's steps
    /// from the usual size down to `FittingFloor`, counted in whole percent
    /// so every step lands exactly; otherwise the scale they set, held to
    /// its range.
    internal IReadOnlyList<double> Scales(double chosen) {
        var number = AppearanceNumber.SpaceIconScale;
        if (!FitsStrip) return [number.Bounded(chosen)];
        int top = Percent(number.Standard), floor = Percent(FittingFloor);
        var step = Math.Max(1, Percent(number.Step ?? number.Standard - FittingFloor));
        return [.. Enumerable.Range(0, ((top - floor) / step) + 1).Select(index => (top - (index * step)) / 100.0)];
    }

    /// The largest scale Spaces are drawn at where the person set `chosen`,
    /// which is the room a well keeps for its track.
    internal double LargestScale(double chosen) => Scales(chosen)[0];

    private static int Percent(double scale) => (int)Math.Round(scale * 100, MidpointRounding.AwayFromZero);

    #endregion

    #region Actions - Lookup

    public static SpaceIconSizing? Named(string? name) => All.FirstOrDefault(sizing => sizing.Name == name);

    #endregion
}
