namespace CrestCore.Contracts;

/// How two pieces that grow beside each other split the room they share:
/// the first's part of it, from a quarter to three quarters, as the weights
/// each keeps. A share travels as its index in `All`, so `All` is
/// append-only.
public sealed class LayoutShare {
    #region Static Variables

    public static readonly LayoutShare Quarter = new(name: "quarter", title: "¼", weight: 1, otherWeight: 3);

    public static readonly LayoutShare Third = new(name: "third", title: "⅓", weight: 1, otherWeight: 2);

    public static readonly LayoutShare Half = new(name: "half", title: "½", weight: 1, otherWeight: 1);

    public static readonly LayoutShare TwoThirds = new(name: "twoThirds", title: "⅔", weight: 2, otherWeight: 1);

    public static readonly LayoutShare ThreeQuarters = new(name: "threeQuarters", title: "¾", weight: 3, otherWeight: 1);

    /// Every share, the first's part growing.
    public static IReadOnlyList<LayoutShare> All { get; } = [Quarter, Third, Half, TwoThirds, ThreeQuarters];

    #endregion

    #region Variables

    public string Name { get; }

    /// The first's part, as a fraction.
    public string Title { get; }

    /// The weight the first piece keeps, and the one the other keeps.
    public int Weight { get; }

    public int OtherWeight { get; }

    /// The first's part of the room.
    public double Fraction => (double)Weight / (Weight + OtherWeight);

    #endregion

    #region Constructors

    private LayoutShare(string name, string title, int weight, int otherWeight) {
        Name = name;
        Title = title;
        Weight = weight;
        OtherWeight = otherWeight;
    }

    #endregion
}
