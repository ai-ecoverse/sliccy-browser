namespace CrestCore.Contracts;

/// A part of a crest a person picks from a gallery. It lists its own choices, each with the edit that wears
/// it and the crest wearing it: the ones that read at a sidebar's size, with no fine tuning, and the one a
/// crest already wears where it is another. A part travels as its index in <see cref="All"/>, so
/// <see cref="All"/> is append-only.
public sealed class CrestPart {
    #region Types

    /// A choice before it is drawn: its name and title, the edit that wears it, and whether the crest does.
    private sealed record Choice(string Name, StudioText Title, SpaceLookEdit Edit, bool IsWorn);

    #endregion

    #region Static Variables

    /// The shape the crest is drawn on.
    public static readonly CrestPart Shape = new(name: "shape", title: "Shape",
        crest => Options(CrestBackplate.Offered, crest.Backplate, shape => new CrestShapeOption(shape)));

    /// How the field is divided.
    public static readonly CrestPart Field = new(name: "field", title: "Field",
        crest => Options(CrestFieldDivision.Offered, crest.FieldDivision, field => new CrestFieldOption(field)));

    /// The band across the field.
    public static readonly CrestPart Band = new(name: "band", title: "Band",
        crest => Options(CrestOrdinary.Offered, crest.Ordinary, band => new CrestBandOption(band)));

    /// The heraldic figure the crest draws. A crest that draws a letter, an emoji or a glyph wears none of them.
    public static readonly CrestPart Emblem = new(name: "emblem", title: "Emblem",
        crest => [.. CrestSymbol.All.Where(symbol => symbol.IsOffered).Select(symbol => new Choice(symbol.Name, new CrestEmblemText(symbol),
            new CrestChargeEdit(Charge: null, symbol), crest.ResolvedCharge == new CrestCharge(CrestChargeKind.Heraldic, symbol)))]);

    /// How many of its figure the crest draws, and how they stand.
    public static readonly CrestPart Arrangement = new(name: "arrangement", title: "Arrangement",
        crest => Options(CrestChargeLayout.Offered, crest.ChargeLayout, layout => new CrestArrangementOption(layout)));

    /// The border around the crest.
    public static readonly CrestPart Border = new(name: "border", title: "Border",
        crest => Options(CrestTrim.Offered, crest.Trim, border => new CrestBorderOption(border)));

    /// The crest's surface and the shadow under it.
    public static readonly CrestPart Finish = new(name: "finish", title: "Finish",
        crest => [.. CrestFinishChoice.All.Select(finish => new Choice(finish.Name, new CrestFinishText(finish),
            new CrestFinishEdit(finish), finish.IsWorn(crest)))]);

    /// Every part, in the order arms are composed.
    public static IReadOnlyList<CrestPart> All { get; } = [Shape, Field, Band, Emblem, Arrangement, Border, Finish];

    #endregion

    #region Variables

    public string Name { get; }

    /// The part's name over its gallery.
    [Localized]
    public string Title { get; }

    private readonly Func<SpaceCrest, IReadOnlyList<Choice>> choices;

    #endregion

    #region Constructors

    private CrestPart(string name, string title, Func<SpaceCrest, IReadOnlyList<Choice>> choices) {
        Name = name;
        Title = title;
        this.choices = choices;
    }

    #endregion

    #region Actions - Lookup

    public static CrestPart? Named(string? name) => All.FirstOrDefault(part => part.Name == name);

    #endregion

    #region Actions - Galleries

    /// This part's gallery for `look`: every choice, drawn as `look`'s crest wearing it, even while `look`
    /// draws a plain icon. No part moves a color, so the tiles share one paint but for the figure each draws.
    internal CrestPartGallery Gallery(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        var crest = look with { IconStyle = SpaceIconStyle.LayeredCrest };
        var paint = SpaceBranding.Normalized(crest).Paint();
        return new(this, [.. choices(look.Crest).Select(choice => {
            var wearing = choice.Edit.Apply(crest);
            return new CrestPartTile(choice.Name, choice.Title, choice.Edit,
                new(wearing, paint with { Charge = wearing.Crest.ResolvedCharge }), choice.IsWorn);
        })]);
    }

    /// The parts a gallery `offered`, and then `worn` where it is none of them, since a crest that already
    /// wears another keeps it.
    private static IReadOnlyList<TPart> Kept<TPart>(IReadOnlyList<TPart> offered, TPart worn) =>
        offered.Contains(worn) ? offered : [.. offered, worn];

    private static IReadOnlyList<Choice> Options<TPart>(IReadOnlyList<TPart> offered, TPart worn, Func<TPart, CrestPartOption> option)
        where TPart : class => [.. Kept(offered, worn).Select(part => {
            var named = option(part);
            return new Choice(named.Name, named.Title, new CrestPartEdit(named), part == worn);
        })];

    #endregion
}
