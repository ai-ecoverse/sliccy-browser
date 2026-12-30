namespace CrestCore.Contracts;

/// The parts of a crest, in the order arms are composed, as More Customization offers them.
public sealed class CrestStudioStep {
    #region Static Variables

    public static readonly CrestStudioStep Shape = new("shape", "Shape", "shield", isCrestOnly: true, [CrestPart.Shape],
        look => new CrestShapeText(look.Crest.Backplate));
    public static readonly CrestStudioStep Field = new("field", "Field", "square.grid.2x2", isCrestOnly: true, [CrestPart.Field],
        look => new CrestFieldText(look.Crest.FieldDivision));
    public static readonly CrestStudioStep Band = new("band", "Band", "rectangle.center.inset.filled", isCrestOnly: true,
        [CrestPart.Band], look => new CrestBandText(look.Crest.Ordinary));
    public static readonly CrestStudioStep Emblem = new("emblem", "Emblem", "seal", isCrestOnly: false,
        [CrestPart.Emblem, CrestPart.Arrangement], EmblemSummary);
    public static readonly CrestStudioStep Border = new("border", "Border", "square.dashed", isCrestOnly: true, [CrestPart.Border],
        look => new CrestBorderText(look.Crest.Trim));
    public static readonly CrestStudioStep Finish = new("finish", "Finish", "light.max", isCrestOnly: true, [CrestPart.Finish],
        look => new CrestFinishText(CrestFinishChoice.WornBy(look.Crest)));

    /// Every step, in the step bar's order.
    public static IReadOnlyList<CrestStudioStep> All { get; } = [Shape, Field, Band, Emblem, Border, Finish];

    #endregion

    #region Variables

    public string Name { get; }

    /// The step's name in the step bar or list.
    [Localized]
    public string Title { get; }

    /// The SF Symbol naming the step.
    public string Symbol { get; }

    /// Whether the step shapes only a crest, so a plain icon has no use for it.
    public bool IsCrestOnly { get; }

    /// The parts of the crest the step picks, in the order its page shows them.
    internal IReadOnlyList<CrestPart> Parts { get; }

    private readonly Func<SpaceBranding, StudioText> summarizing;

    #endregion

    #region Constructors

    private CrestStudioStep(string name, string title, string symbol, bool isCrestOnly, IReadOnlyList<CrestPart> parts,
        Func<SpaceBranding, StudioText> summarizing) {
        Name = name;
        Title = title;
        Symbol = symbol;
        IsCrestOnly = isCrestOnly;
        Parts = parts;
        this.summarizing = summarizing;
    }

    #endregion

    #region Actions - Lookup

    public static CrestStudioStep? Named(string? name) => All.FirstOrDefault(step => step.Name == name);

    #endregion

    #region Actions - Looks

    /// What `look` has chosen at this step, in a word or two.
    internal StudioText Summary(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return summarizing(look);
    }

    /// A plain icon by that name, and a crest by its heraldic figure's or by what else its emblem is drawn from.
    private static StudioText EmblemSummary(SpaceBranding look) {
        if (look.IconStyle != SpaceIconStyle.LayeredCrest) return new SpaceIconStyleText(look.IconStyle);
        var charge = look.Crest.ResolvedCharge;
        return charge.Kind == CrestChargeKind.Heraldic
            ? new CrestEmblemText(charge.Symbol ?? look.Crest.Symbol)
            : new CrestEmblemSourceText(charge.Kind);
    }

    #endregion
}
