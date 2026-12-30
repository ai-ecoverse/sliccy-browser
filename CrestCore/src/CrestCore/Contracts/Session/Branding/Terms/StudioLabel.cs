namespace CrestCore.Contracts;

/// Captions the Crest Studio uses for a plain-symbol icon's figure and disabled crest layers.
public sealed class StudioLabel {
    #region Static Variables

    /// The caption for a plain icon's figure swatch.
    public static readonly StudioLabel IconColor = new("iconColor", "Color");

    /// What to do to color a crest layer while the Space wears a plain icon.
    public static readonly StudioLabel ChooseCrest = new("chooseCrest", "Choose Crest under Emblem to color the crest");

    public static IReadOnlyList<StudioLabel> All { get; } = [IconColor, ChooseCrest];

    #endregion

    #region Variables

    public string Name { get; }

    [Localized]
    public string Title { get; }

    #endregion

    #region Constructors

    private StudioLabel(string name, string title) {
        Name = name;
        Title = title;
    }

    #endregion

    #region Actions - Lookup

    public static StudioLabel? Named(string? name) => All.FirstOrDefault(label => label.Name == name);

    #endregion
}
