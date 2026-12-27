namespace CrestCore.Contracts;

/// How a crest is finished: its surface and the shadow under it, chosen together.
public sealed class CrestFinishChoice {
    #region Static Variables

    public static readonly CrestFinishChoice Flat = new("flat", "Flat", CrestFinish.Flat, CrestDepth.None);
    public static readonly CrestFinishChoice Shadow = new("shadow", "Shadow", CrestFinish.Flat, CrestDepth.Soft);
    public static readonly CrestFinishChoice Sheen = new("sheen", "Sheen", CrestFinish.Sheen, CrestDepth.Lifted);
    public static readonly CrestFinishChoice Embossed = new("embossed", "Embossed", CrestFinish.Embossed, CrestDepth.Soft);

    public static IReadOnlyList<CrestFinishChoice> All { get; } = [Flat, Shadow, Sheen, Embossed];

    #endregion

    #region Variables

    public string Name { get; }

    /// The finish choice's name in the gallery.
    [Localized]
    public string Title { get; }

    public CrestFinish Finish { get; }

    public CrestDepth Depth { get; }

    #endregion

    #region Constructors

    private CrestFinishChoice(string name, string title, CrestFinish finish, CrestDepth depth) {
        Name = name;
        Title = title;
        Finish = finish;
        Depth = depth;
    }

    #endregion

    #region Actions - Lookup

    public static CrestFinishChoice? Named(string? name) => All.FirstOrDefault(choice => choice.Name == name);

    #endregion

    #region Actions - Looks

    /// The finish `crest` wears. Every surface a crest has is one of them, so a crest always wears one.
    internal static CrestFinishChoice WornBy(SpaceCrest crest) => All.First(choice => choice.IsWorn(crest));

    /// Whether `crest` is finished this way: its surface, and for a flat one, whether it casts a shadow.
    internal bool IsWorn(SpaceCrest crest) {
        ArgumentNullException.ThrowIfNull(crest);
        return crest.Finish == Finish
            && (Finish != CrestFinish.Flat || (crest.Depth == CrestDepth.None) == (Depth == CrestDepth.None));
    }

    /// `crest` finished this way.
    internal SpaceCrest Applying(SpaceCrest crest) {
        ArgumentNullException.ThrowIfNull(crest);
        return crest with { Finish = Finish, Depth = Depth };
    }

    #endregion
}
