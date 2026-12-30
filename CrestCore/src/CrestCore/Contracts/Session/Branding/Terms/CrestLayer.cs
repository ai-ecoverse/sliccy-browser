namespace CrestCore.Contracts;

/// A part of a crest that wears a color of its own. Each layer knows its entry in a layered crest
/// palette, its role when the crest follows the Space's colors, how to read and write its index on a
/// crest, whether the crest draws it, and the step and hint that enable it, where a step does.
public sealed class CrestLayer {
    #region Static Variables

    public static readonly CrestLayer Field = new(slot: 0, name: "field", title: "Field", role: SpaceWell.Pattern,
        enablingStep: CrestStudioStep.Shape, enablingHint: "Choose a shape to color its field", isIconFigure: false,
        index: crest => crest.BackplateColorIndex, indexing: (crest, value) => crest with { BackplateColorIndex = value },
        draws: crest => crest.Backplate != CrestBackplate.None);

    public static readonly CrestLayer SecondField = new(slot: 1, name: "secondField", title: "Second field",
        role: SpaceWell.Background, enablingStep: CrestStudioStep.Field,
        enablingHint: "Divide the field to use a second color", isIconFigure: false,
        index: crest => crest.SecondaryFieldColorIndex, indexing: (crest, value) => crest with { SecondaryFieldColorIndex = value },
        draws: crest => crest.Backplate != CrestBackplate.None && crest.FieldDivision != CrestFieldDivision.Plain);

    public static readonly CrestLayer Band = new(slot: 2, name: "band", title: "Band", role: SpaceWell.Accent,
        enablingStep: CrestStudioStep.Band, enablingHint: "Choose a band to color it", isIconFigure: false,
        index: crest => crest.OrdinaryColorIndex, indexing: (crest, value) => crest with { OrdinaryColorIndex = value },
        draws: crest => crest.Backplate != CrestBackplate.None && crest.Ordinary != CrestOrdinary.None);

    public static readonly CrestLayer Emblem = new(slot: 3, name: "emblem", title: "Emblem", role: SpaceWell.Accent,
        enablingStep: CrestStudioStep.Emblem, enablingHint: "Choose an emblem to color it", isIconFigure: true,
        index: crest => crest.SymbolColorIndex, indexing: (crest, value) => crest with { SymbolColorIndex = value },
        draws: crest => crest.ResolvedCharge.Kind != CrestChargeKind.None);

    public static readonly CrestLayer Border = new(slot: 4, name: "border", title: "Border", role: SpaceWell.Accent,
        enablingStep: CrestStudioStep.Border, enablingHint: "Choose a border to color it", isIconFigure: false,
        index: crest => crest.TrimColorIndex, indexing: (crest, value) => crest with { TrimColorIndex = value },
        draws: crest => crest.Trim != CrestTrim.None);

    public static readonly CrestLayer Edge = new(slot: 5, name: "edge", title: "Edge", role: SpaceWell.Background,
        enablingStep: null, enablingHint: null, isIconFigure: false,
        index: crest => crest.EdgeColorIndex, indexing: (crest, value) => crest with { EdgeColorIndex = value },
        draws: crest => crest.Backplate != CrestBackplate.None && (crest.EdgeWidth > 0 || crest.ShowsOutline));

    /// Every layer, in the order its swatches show and its palette entries sit.
    public static IReadOnlyList<CrestLayer> All { get; } = [Field, SecondField, Band, Emblem, Border, Edge];

    #endregion

    #region Variables

    /// The layer's entry in a crest palette with a color for each layer.
    public int Slot { get; }

    public string Name { get; }

    /// The layer's name on a crest's stage.
    [Localized]
    public string Title { get; }

    /// The Space color the layer wears while the crest follows the Space.
    public SpaceWell Role { get; }

    /// The step that gives a crest this layer, or null for one only a template gives it.
    public CrestStudioStep? EnablingStep { get; }

    /// What to do to draw this layer on a crest, or null where no step gives it.
    [Localized]
    public string? EnablingHint { get; }

    /// Whether the layer is the figure a plain icon draws in place of a crest.
    public bool IsIconFigure { get; }

    private readonly Func<SpaceCrest, int> index;
    private readonly Func<SpaceCrest, int, SpaceCrest> indexing;
    private readonly Func<SpaceCrest, bool> draws;

    #endregion

    #region Constructors

    private CrestLayer(int slot, string name, string title, SpaceWell role, CrestStudioStep? enablingStep, string? enablingHint,
        bool isIconFigure, Func<SpaceCrest, int> index, Func<SpaceCrest, int, SpaceCrest> indexing, Func<SpaceCrest, bool> draws) {
        Slot = slot;
        Name = name;
        Title = title;
        Role = role;
        EnablingStep = enablingStep;
        EnablingHint = enablingHint;
        IsIconFigure = isIconFigure;
        this.index = index;
        this.indexing = indexing;
        this.draws = draws;
    }

    #endregion

    #region Actions - Lookup

    public static CrestLayer? Named(string? name) => All.FirstOrDefault(layer => layer.Name == name);

    #endregion

    #region Actions - Looks

    /// The palette entry index this layer reads on `crest`.
    internal int ColorIndex(SpaceCrest crest) => index(crest);

    /// `crest` with this layer's palette index set to `value`.
    internal SpaceCrest WithColorIndex(SpaceCrest crest, int value) => indexing(crest, value);

    /// Whether `look` draws this layer at all: a plain icon draws only its figure.
    internal bool IsDrawn(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return look.IconStyle == SpaceIconStyle.LayeredCrest ? draws(look.Crest) : IsIconFigure;
    }

    /// Whether `look`'s stage shows this layer: a crest's where it is drawn or a step gives it, a plain icon's
    /// only as its figure.
    internal bool IsShown(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return IsDrawn(look) || look.IconStyle == SpaceIconStyle.LayeredCrest && EnablingStep is not null;
    }

    /// The step that gives `look` this layer, if one does: a plain icon becomes a crest under Emblem first.
    internal CrestStudioStep? StepFor(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return look.IconStyle == SpaceIconStyle.LayeredCrest ? EnablingStep : CrestStudioStep.Emblem;
    }

    /// The layer's caption on `look`'s stage: a plain icon's figure is its Color.
    internal StudioText TitleIn(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return look.IconStyle == SpaceIconStyle.LayeredCrest || !IsIconFigure
            ? new CrestLayerTitleText(this)
            : new StudioLabelText(StudioLabel.IconColor);
    }

    /// What to do to draw this layer in `look`, if a step does.
    internal StudioText? EnablingHintFor(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        if (look.IconStyle != SpaceIconStyle.LayeredCrest) return new StudioLabelText(StudioLabel.ChooseCrest);
        return EnablingHint is null ? null : new CrestLayerHintText(this);
    }

    /// The fill this layer wears in `look`: a plain icon's figure wears the Accent.
    internal ColorFill Fill(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return look.IconStyle == SpaceIconStyle.SimpleSymbol && IsIconFigure
            ? look.AccentFill
            : look.CrestEntryFill(index(look.Crest));
    }

    /// `look` with this layer painted `fill`.
    internal SpaceBranding Setting(SpaceBranding look, ColorFill fill) {
        ArgumentNullException.ThrowIfNull(look);
        ArgumentNullException.ThrowIfNull(fill);
        return look.WithCrestLayerFill(this, fill);
    }

    /// This layer as the Studio shows it for `look`: its drawn fill, whether it is drawn and shown, its enabling
    /// step and its captions.
    internal CrestLayerPaint Paint(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return new(this, Fill(look).Drawn(), IsDrawn(look), IsShown(look), StepFor(look), TitleIn(look), EnablingHintFor(look));
    }

    #endregion
}
