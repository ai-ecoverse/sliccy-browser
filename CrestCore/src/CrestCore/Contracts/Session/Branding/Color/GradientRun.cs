namespace CrestCore.Contracts;

/// The colors a gradient passes through from its start to its end, worked out once for each way a
/// platform draws them: the few <see cref="Bends"/> a perceptual blender needs, and the dense
/// <see cref="Stops"/> a renderer that blends neighbors in sRGB draws as the same gradient.
internal sealed class GradientRun {
    #region Static Variables

    /// How many OKLab steps fill each span between two bends.
    private const int DenseSteps = 6;

    #endregion

    #region Variables

    private readonly IReadOnlyList<BrandColor> colors;
    private readonly List<DrawnStop> stops;

    /// The gradient's own colors, with the stops between far hues that turn it round the wheel.
    internal IReadOnlyList<DrawnStop> Bends { get; }

    /// The bends, each span between two filled with `DenseSteps` stops mixed in OKLab.
    internal IReadOnlyList<DrawnStop> Stops => stops;

    /// The run that comes back to its first color.
    internal GradientRun Closed => new([.. colors, colors[0]]);

    #endregion

    #region Constructors

    /// The run through `colors`, at least two.
    internal GradientRun(IReadOnlyList<BrandColor> colors) {
        this.colors = colors;
        Bends = PerceptualColor.BlendingStops(colors);
        stops = [Bends[0]];
        for (int index = 1; index < Bends.Count; index++) {
            var (from, to) = (Bends[index - 1], Bends[index]);
            for (int step = 1; step <= DenseSteps; step++) {
                double amount = (double)step / DenseSteps;
                stops.Add(new(PerceptualColor.Mix(from.Color, to.Color, amount), from.Location + ((to.Location - from.Location) * amount)));
            }
        }
    }

    #endregion

    #region Actions - Colors

    /// The color `fraction` of the way along, mixed in OKLab between the two stops either side of it,
    /// or the first color before the second stop or past the last.
    internal BrandColor ColorAt(double fraction) {
        int after = stops.FindIndex(stop => stop.Location >= fraction);
        if (after <= 0) return stops[0].Color;
        var (from, to) = (stops[after - 1], stops[after]);
        double span = to.Location - from.Location;
        return PerceptualColor.Mix(from.Color, to.Color, span > 0 ? (fraction - from.Location) / span : 0);
    }

    /// The color at the middle of each of `wedges` equal parts of the run.
    internal IReadOnlyList<BrandColor> Sweep(int wedges) =>
        [.. Enumerable.Range(0, wedges).Select(wedge => ColorAt((wedge + 0.5) / wedges))];

    #endregion
}
