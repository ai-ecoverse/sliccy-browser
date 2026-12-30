namespace CrestCore.Contracts;

/// Named easing curves used by timed `DesignMotion` tokens, each with the
/// control points of its cubic curve. `All` is append-only.
[HasVisitor]
public sealed class DesignMotionEase {
    #region Static Variables

    /// Starts slowly and accelerates to the end.
    public static readonly DesignMotionEase EaseIn = new(name: "easeIn", 0.42, 0, 1, 1);

    /// Starts quickly and decelerates to rest.
    public static readonly DesignMotionEase EaseOut = new(name: "easeOut", 0, 0, 0.58, 1);

    /// Starts and ends smoothly, accelerating through the middle.
    public static readonly DesignMotionEase EaseInOut = new(name: "easeInOut", 0.42, 0, 0.58, 1);

    /// Every named easing curve, in wire tag order.
    public static IReadOnlyList<DesignMotionEase> All { get; } = [EaseIn, EaseOut, EaseInOut];

    #endregion

    #region Variables

    /// The curve's stable name.
    public string Name { get; }

    public double FirstControlX { get; }
    public double FirstControlY { get; }
    public double SecondControlX { get; }
    public double SecondControlY { get; }

    #endregion

    #region Constructors

    private DesignMotionEase(string name, double firstControlX, double firstControlY, double secondControlX,
        double secondControlY) {
        Name = name;
        FirstControlX = firstControlX;
        FirstControlY = firstControlY;
        SecondControlX = secondControlX;
        SecondControlY = secondControlY;
    }

    #endregion

    #region Actions - Lookup

    /// The easing curve named `name`, or null if none matches.
    public static DesignMotionEase? Named(string? name) => All.FirstOrDefault(ease => ease.Name == name);

    #endregion
}
