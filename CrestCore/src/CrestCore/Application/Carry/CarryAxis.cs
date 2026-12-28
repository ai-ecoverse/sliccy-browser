using CrestCore.Contracts;

namespace CrestCore.Application;

/// The way a holder's rows follow one another: down a column, as a sidebar's
/// lists and a rail's chips, or across a line, as a bar's chips. A carry
/// measures along it where rows close behind a lifted row and open room for
/// a carried one, and across it where rows share a line.
internal sealed class CarryAxis {
    #region Static Variables

    /// Rows one under another, measured down.
    internal static readonly CarryAxis Down = new(name: "down", along: point => point.Y, crossAlong: point => point.X,
        start: frame => frame.Y, length: frame => frame.Height, crossStart: frame => frame.X, crossLength: frame => frame.Width,
        placed: (frame, start, length) => frame with { Y = start, Height = length });

    /// Rows side by side, measured across.
    internal static readonly CarryAxis Across = new(name: "across", along: point => point.X, crossAlong: point => point.Y,
        start: frame => frame.X, length: frame => frame.Width, crossStart: frame => frame.Y, crossLength: frame => frame.Height,
        placed: (frame, start, length) => frame with { X = start, Width = length });

    internal static IReadOnlyList<CarryAxis> All { get; } = [Down, Across];

    #endregion

    #region Variables

    internal string Name { get; }

    /// The axis across this one.
    internal CarryAxis Cross => All.First(axis => axis != this);

    private readonly Func<CarryPoint, double> along;
    private readonly Func<CarryPoint, double> crossAlong;
    private readonly Func<LayoutFrame, double> start;
    private readonly Func<LayoutFrame, double> length;
    private readonly Func<LayoutFrame, double> crossStart;
    private readonly Func<LayoutFrame, double> crossLength;
    private readonly Func<LayoutFrame, double, double, LayoutFrame> placed;

    #endregion

    #region Constructors

    private CarryAxis(string name, Func<CarryPoint, double> along, Func<CarryPoint, double> crossAlong, Func<LayoutFrame, double> start,
        Func<LayoutFrame, double> length, Func<LayoutFrame, double> crossStart, Func<LayoutFrame, double> crossLength,
        Func<LayoutFrame, double, double, LayoutFrame> placed) {
        Name = name;
        this.along = along;
        this.crossAlong = crossAlong;
        this.start = start;
        this.length = length;
        this.crossStart = crossStart;
        this.crossLength = crossLength;
        this.placed = placed;
    }

    #endregion

    #region Actions - Measuring

    /// How far along the axis `point` stands.
    internal double Along(CarryPoint point) => along(point);

    /// Where `frame` starts along the axis.
    internal double Start(LayoutFrame frame) => start(frame);

    /// How long `frame` runs along the axis.
    internal double Length(LayoutFrame frame) => length(frame);

    /// Where `frame` ends along the axis.
    internal double End(LayoutFrame frame) => start(frame) + length(frame);

    /// Where the middle of `frame` stands along the axis.
    internal double Middle(LayoutFrame frame) => start(frame) + (length(frame) / 2);

    /// Whether `frame` and `other` stand in one line: they overlap across
    /// the axis, as rows of one column or chips of one bar do.
    internal bool SharesLine(LayoutFrame frame, LayoutFrame other) =>
        crossStart(frame) + crossLength(frame) > crossStart(other) && crossStart(frame) < crossStart(other) + crossLength(other);

    /// How far `point` stands past `frame` along the axis, before it or
    /// after it, or nothing while it is level with it.
    internal double Distance(CarryPoint point, LayoutFrame frame) {
        double at = along(point);
        return at < start(frame) ? start(frame) - at : at > End(frame) ? at - End(frame) : 0;
    }

    /// How far `point` stands beside `frame` across the axis, or nothing
    /// while it is within the frame's breadth.
    internal double CrossDistance(CarryPoint point, LayoutFrame frame) {
        double at = crossAlong(point);
        double first = crossStart(frame), last = crossStart(frame) + crossLength(frame);
        return at < first ? first - at : at > last ? at - last : 0;
    }

    #endregion

    #region Actions - Shaping

    /// `frame` starting at `start` along the axis and running `length`, as
    /// broad as it was across it.
    internal LayoutFrame Placed(LayoutFrame frame, double start, double length) => placed(frame, start, Math.Max(0, length));

    /// A line of no length across `frame` at `at` along the axis.
    internal LayoutFrame Edge(LayoutFrame frame, double at) => placed(frame, at, 0);

    /// `frame` drawn in by `inset` at each end along the axis.
    internal LayoutFrame Inset(LayoutFrame frame, double inset) => Placed(frame, start(frame) + inset, length(frame) - (2 * inset));

    /// `frame` grown to run at least `reach` along the axis, about its middle.
    internal LayoutFrame Reaching(LayoutFrame frame, double reach) =>
        length(frame) >= reach ? frame : Placed(frame, Middle(frame) - (reach / 2), reach);

    #endregion
}
