namespace CrestCore.Contracts;

/// How one of the two icons a tab shows stands once a Peek opened from it has
/// come forward: the peeked site's in front, and the tab's own moved down and
/// back behind it. Offsets are shares of the favicon's size, down and to the
/// trailing side; an angle turns clockwise. The constants describe the way
/// there, which every platform plays on the spring that carries the Peek.
/// `All` is append-only.
public sealed class DesignTabPeekPose {
    #region Static Variables

    /// How long the icons take, against the length of the Peek's own spring:
    /// the peeked site's goes up and over while the card grows and settles.
    public const double SpringFactor = 1.8;

    /// How high the peeked site's icon rises out from behind the tab's own
    /// before it comes forward, as a share of the favicon's size.
    public const double Rise = 0.62;

    /// The scale the peeked site's icon starts at behind the tab's own.
    public const double HiddenScale = 0.36;

    /// The scale it has once it stands clear of the tab's own.
    public const double ClearScale = 0.56;

    /// How far along the way it passes in front.
    public const double Crossing = 0.5;

    /// How much of the way it takes to fade in as it leaves.
    public const double FadeShare = 0.125;

    /// How little of the way counts as none under Reduce Motion, where the
    /// icons stand still and only fade.
    public const double Stillness = 0.05;

    /// The peeked site's icon's share of the card it is drawn on.
    public const double IconShare = 0.9;

    /// The card's corner radius, as a share of its size.
    public const double CornerShare = 0.24;

    /// How long after a page finishes loading its site is taken to have no
    /// icon, when the engine found none.
    public const int IconWaitMilliseconds = 3000;

    /// The peeked site's icon, over the tab's own.
    public static readonly DesignTabPeekPose Front = new(name: "front", scale: 0.8, x: 0.15, y: -0.14);

    /// The tab's own icon, under the peeked site's.
    public static readonly DesignTabPeekPose Back = new(name: "back", scale: 0.74, x: -0.17, y: 0.17, opacity: 0.8, angle: -7);

    /// The peeked site's icon where statuses replace a tab's icon.
    public static readonly DesignTabPeekPose ReplacingFront = new(name: "replacingFront", scale: 1, x: 0, y: 0);

    /// The tab's own icon where statuses replace it.
    public static readonly DesignTabPeekPose ReplacingBack = new(name: "replacingBack", scale: 0.7, x: 0, y: 0.12, opacity: 0);

    public static IReadOnlyList<DesignTabPeekPose> All { get; } = [Front, Back, ReplacingFront, ReplacingBack];

    #endregion

    #region Variables

    public string Name { get; }
    public double Scale { get; }
    public double X { get; }
    public double Y { get; }
    public double Opacity { get; }
    public double Angle { get; }

    #endregion

    #region Constructors

    private DesignTabPeekPose(string name, double scale, double x, double y, double opacity = 1, double angle = 0) {
        Name = name;
        Scale = scale;
        X = x;
        Y = y;
        Opacity = opacity;
        Angle = angle;
    }

    #endregion
}
