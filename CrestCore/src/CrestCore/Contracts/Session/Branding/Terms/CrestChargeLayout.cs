namespace CrestCore.Contracts;

/// How many figures a crest repeats, and how. Each layout carries its shared scale and spacing proportions,
/// while placement depends on each glyph's measured box and runs through the generated visitor.
[HasVisitor]
public sealed class CrestChargeLayout {
    #region Types

    /// Each platform places each arrangement's figures, so its renderer switches over the kind.
    public enum Kinds { Single, Paired, Trio, Quad, Ring }

    #endregion

    #region Static Variables

    /// How many figures a ring layout places around the center.
    public const int RingCount = 5;

    /// The ring layout's radius as a fraction of the icon size.
    public const double RingRadiusFraction = 0.2;

    /// One figure centered on the field.
    public static readonly CrestChargeLayout Single = new(kind: Kinds.Single, name: "single", title: "One",
        drawnSince: CrestVocabulary.Baseline, baseScale: 0.31);

    /// Two figures side by side.
    public static readonly CrestChargeLayout Paired = new(kind: Kinds.Paired, name: "paired", title: "Two",
        drawnSince: CrestVocabulary.Baseline, baseScale: 0.22, horizontalSpacing: 0.07);

    /// One figure over a pair of figures.
    public static readonly CrestChargeLayout Trio = new(kind: Kinds.Trio, name: "trio", title: "Three",
        drawnSince: CrestVocabulary.Baseline, baseScale: 0.18, horizontalSpacing: 0.07, verticalSpacing: -0.03);

    /// Four figures arranged two over two.
    public static readonly CrestChargeLayout Quad = new(kind: Kinds.Quad, name: "quad", title: "Four",
        drawnSince: CrestVocabulary.Studio, baseScale: 0.17, horizontalSpacing: 0.08, verticalSpacing: 0.02);

    /// Five figures arranged in a ring around the center.
    public static readonly CrestChargeLayout Ring = new(kind: Kinds.Ring, name: "ring", title: "Ring",
        drawnSince: CrestVocabulary.Studio, baseScale: 0.13);

    /// Every charge layout, in wire tag order.
    public static IReadOnlyList<CrestChargeLayout> All { get; } = [Single, Paired, Trio, Quad, Ring];

    /// The arrangements More Customization offers, in the order its gallery shows them.
    internal static IReadOnlyList<CrestChargeLayout> Offered { get; } = [Single, Paired, Trio];

    #endregion

    #region Variables

    /// The member case tag for this layout.
    public Kinds Kind { get; }

    /// The stored and wire name of this layout.
    public string Name { get; }

    /// The term's name in the Studio.
    [Localized]
    public string Title { get; }

    /// The first vocabulary that draws it.
    public CrestVocabulary DrawnSince { get; }

    /// Each figure's base point size as a fraction of the icon size.
    public double BaseScale { get; }

    /// The horizontal gap between figures in a row as a fraction of the icon size.
    public double HorizontalSpacing { get; }

    /// The vertical gap between rows as a fraction of the icon size.
    public double VerticalSpacing { get; }

    #endregion

    #region Constructors

    private CrestChargeLayout(Kinds kind, string name, string title, CrestVocabulary drawnSince, double baseScale,
        double horizontalSpacing = 0, double verticalSpacing = 0) {
        Kind = kind;
        Name = name;
        Title = title;
        DrawnSince = drawnSince;
        BaseScale = baseScale;
        HorizontalSpacing = horizontalSpacing;
        VerticalSpacing = verticalSpacing;
    }

    #endregion

    #region Actions - Lookup

    /// The charge layout with stored name `name`, or null if none matches.
    public static CrestChargeLayout? Named(string? name) => All.FirstOrDefault(chargeLayout => chargeLayout.Name == name);

    #endregion
}
