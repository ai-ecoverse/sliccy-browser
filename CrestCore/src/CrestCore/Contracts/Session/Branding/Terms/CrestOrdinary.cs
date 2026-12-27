namespace CrestCore.Contracts;

/// The band or cross laid over a crest's field. Bands drawn by stroking a fixed centre line carry that path
/// in the unit box; bands whose filled shape scales with the crest's ordinary width or follows the plate are
/// computed through the generated visitor using the proportions declared here.
[HasVisitor]
public sealed class CrestOrdinary {
    #region Types

    /// Each platform draws each band's path, so its renderer switches over the kind.
    public enum Kinds { None, Pale, Fess, Bend, Chevron, Cross, Saltire, Chief, Bordure, Pall, Pile, Canton, Roundel }

    #endregion

    #region Static Variables

    /// The default band width as a fraction of the plate's short side.
    public const double BandFraction = 0.17;

    /// The miter limit applied to stroked bands.
    public const double StrokeMiterLimit = 10;

    /// How much taller a chief is than the base band width.
    public const double ChiefHeightMultiplier = 1.4;

    /// The bordure's inward width as a fraction of the plate width.
    public const double BordureWidthFraction = 0.09;

    /// Half a pile's top width as a fraction of the plate width.
    public const double PileHalfWidthFraction = 0.28;

    /// The top edge of a pile in unit coordinates.
    public const double PileTopY = -0.02;

    /// The tip of a pile in unit coordinates.
    public const double PileTipY = 0.8;

    /// A canton's side as a fraction of the plate's short side.
    public const double CantonSideFraction = 0.36;

    /// A roundel's diameter as a fraction of the plate's short side.
    public const double RoundelDiameterFraction = 0.34;

    /// No band over the field.
    public static readonly CrestOrdinary None = new(kind: Kinds.None, name: "none", title: "None",
        drawnSince: CrestVocabulary.Baseline);

    /// A vertical band down the middle of the plate.
    public static readonly CrestOrdinary Pale = new(kind: Kinds.Pale, name: "pale", title: "Pale",
        drawnSince: CrestVocabulary.Baseline);

    /// A horizontal band across the middle of the plate.
    public static readonly CrestOrdinary Fess = new(kind: Kinds.Fess, name: "fess", title: "Fess",
        drawnSince: CrestVocabulary.Baseline);

    /// A diagonal band from top-left to bottom-right.
    public static readonly CrestOrdinary Bend = new(kind: Kinds.Bend, name: "bend", title: "Bend",
        drawnSince: CrestVocabulary.Baseline, unitPath: "M-0.1 -0.1L1.1 1.1");

    /// An upward chevron band across the lower field.
    public static readonly CrestOrdinary Chevron = new(kind: Kinds.Chevron, name: "chevron", title: "Chevron",
        drawnSince: CrestVocabulary.Baseline, unitPath: "M0.04 0.78L0.5 0.34L0.96 0.78");

    /// A vertical and horizontal band meeting at the center.
    public static readonly CrestOrdinary Cross = new(kind: Kinds.Cross, name: "cross", title: "Cross",
        drawnSince: CrestVocabulary.Baseline);

    /// Two diagonal bands crossing at the center.
    public static readonly CrestOrdinary Saltire = new(kind: Kinds.Saltire, name: "saltire", title: "Saltire",
        drawnSince: CrestVocabulary.Baseline, unitPath: "M-0.1 -0.1L1.1 1.1M1.1 -0.1L-0.1 1.1");

    /// A broad band across the top of the plate.
    public static readonly CrestOrdinary Chief = new(kind: Kinds.Chief, name: "chief", title: "Chief",
        drawnSince: CrestVocabulary.Baseline);

    /// The plate's own outline drawn inward around its edge.
    public static readonly CrestOrdinary Bordure = new(kind: Kinds.Bordure, name: "bordure", title: "Bordure",
        drawnSince: CrestVocabulary.Baseline);

    /// A Y-shaped band meeting at the center of the plate.
    public static readonly CrestOrdinary Pall = new(kind: Kinds.Pall, name: "pall", title: "Pall",
        drawnSince: CrestVocabulary.Studio, unitPath: "M0.02 0.02L0.5 0.5M0.98 0.02L0.5 0.5M0.5 0.5L0.5 1.02");

    /// A wedge descending from the top edge toward the base.
    public static readonly CrestOrdinary Pile = new(kind: Kinds.Pile, name: "pile", title: "Pile",
        drawnSince: CrestVocabulary.Studio);

    /// A square in the upper-left corner of the plate.
    public static readonly CrestOrdinary Canton = new(kind: Kinds.Canton, name: "canton", title: "Canton",
        drawnSince: CrestVocabulary.Studio);

    /// A circle centered on the field.
    public static readonly CrestOrdinary Roundel = new(kind: Kinds.Roundel, name: "roundel", title: "Roundel",
        drawnSince: CrestVocabulary.Studio);

    /// Every ordinary, in wire tag order.
    public static IReadOnlyList<CrestOrdinary> All { get; } =
        [None, Pale, Fess, Bend, Chevron, Cross, Saltire, Chief, Bordure, Pall, Pile, Canton, Roundel];

    /// The bands More Customization offers, in the order its gallery shows them.
    internal static IReadOnlyList<CrestOrdinary> Offered { get; } = [None, Pale, Fess, Bend, Chevron, Cross, Saltire, Chief];

    #endregion

    #region Variables

    /// The member case tag for this ordinary.
    public Kinds Kind { get; }

    /// The stored and wire name of this ordinary.
    public string Name { get; }

    /// The band's name in the gallery.
    [Localized]
    public string Title { get; }

    /// The first vocabulary that draws the band.
    public CrestVocabulary DrawnSince { get; }

    /// The centre-line path in the unit box for bands drawn by stroking a line, or null for filled or plate-following bands.
    public string? UnitPath { get; }

    #endregion

    #region Constructors

    private CrestOrdinary(Kinds kind, string name, string title, CrestVocabulary drawnSince, string? unitPath = null) {
        Kind = kind;
        Name = name;
        Title = title;
        DrawnSince = drawnSince;
        UnitPath = unitPath;
    }

    #endregion

    #region Actions - Lookup

    /// The ordinary with stored name `name`, or null if none matches.
    public static CrestOrdinary? Named(string? name) => All.FirstOrDefault(ordinary => ordinary.Name == name);

    #endregion
}
