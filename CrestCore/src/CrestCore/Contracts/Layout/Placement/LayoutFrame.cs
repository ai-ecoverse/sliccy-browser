namespace CrestCore.Contracts;

/// A rectangle in the window, in points from the window's top-left corner,
/// which the core gives every edge, corner, component and the page.
public sealed record LayoutFrame(double X, double Y, double Width, double Height) {
    #region Static Variables

    public static readonly LayoutFrame Zero = new(0, 0, 0, 0);

    #endregion

    #region Variables

    public double MaxX => X + Width;

    public double MaxY => Y + Height;

    public double MidX => X + (Width / 2);

    public double MidY => Y + (Height / 2);

    /// The frame covers no area.
    public bool IsEmpty => Width <= 0 || Height <= 0;

    #endregion

    #region Actions - Measuring

    /// Whether the point at `x` and `y` stands in the frame: on its top or
    /// leading edge, or inside it, never on its bottom or trailing edge.
    public bool Contains(double x, double y) => x >= X && x < MaxX && y >= Y && y < MaxY;

    /// Whether `other` lies wholly within the frame, edges included.
    public bool Contains(LayoutFrame other) => other.X >= X && other.MaxX <= MaxX && other.Y >= Y && other.MaxY <= MaxY;

    /// Whether the frame and `other` overlap by more than an edge.
    public bool Intersects(LayoutFrame other) => X < other.MaxX && other.X < MaxX && Y < other.MaxY && other.Y < MaxY;

    /// The part of the frame `other` also covers, which is empty where they
    /// only touch, or null where they lie apart.
    public LayoutFrame? Intersection(LayoutFrame other) {
        double left = Math.Max(X, other.X), right = Math.Min(MaxX, other.MaxX);
        double top = Math.Max(Y, other.Y), bottom = Math.Min(MaxY, other.MaxY);
        return left > right || top > bottom ? null : new(left, top, right - left, bottom - top);
    }

    /// The smallest frame that holds both the frame and `other`.
    public LayoutFrame Union(LayoutFrame other) {
        double left = Math.Min(X, other.X), top = Math.Min(Y, other.Y);
        return new(left, top, Math.Max(MaxX, other.MaxX) - left, Math.Max(MaxY, other.MaxY) - top);
    }

    /// The frame moved `dx` across and `dy` down.
    public LayoutFrame Offset(double dx, double dy) => this with { X = X + dx, Y = Y + dy };

    #endregion

    #region Actions - Reflecting

    /// The frame in a mirror stood along the window's left edge, which turns
    /// what reads right to left into what reads left to right. Its own
    /// inverse.
    internal LayoutFrame Reflected() => this with { X = -MaxX };

    #endregion

    #region Actions - Shaping

    /// The frame drawn in by `top`, `leading`, `bottom` and `trailing`, never
    /// narrower or shorter than nothing.
    public LayoutFrame Inset(double top = 0, double leading = 0, double bottom = 0, double trailing = 0) =>
        new(X + leading, Y + top, Math.Max(0, Width - leading - trailing), Math.Max(0, Height - top - bottom));

    /// The frame reaching `across` further at each side and `down` further
    /// above and below; short of them where either is negative.
    public LayoutFrame Grown(double across, double down) => Inset(-down, -across, -down, -across);

    /// The frame's first `length` points across it, from its leading end.
    public LayoutFrame Leading(double length) => this with { Width = Math.Min(Width, Math.Max(0, length)) };

    /// The frame's last `length` points across it, at its trailing end.
    public LayoutFrame Trailing(double length) {
        var width = Math.Min(Width, Math.Max(0, length));
        return new(MaxX - width, Y, width, Height);
    }

    /// The frame's first `length` points down it, from its top.
    public LayoutFrame Top(double length) => this with { Height = Math.Min(Height, Math.Max(0, length)) };

    /// The frame's last `length` points down it, at its bottom.
    public LayoutFrame Bottom(double length) {
        var height = Math.Min(Height, Math.Max(0, length));
        return new(X, MaxY - height, Width, height);
    }

    #endregion
}
