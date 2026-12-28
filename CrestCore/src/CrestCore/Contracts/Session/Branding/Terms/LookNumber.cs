namespace CrestCore.Contracts;

/// A number of a Space's look a person moves with a slider, from none at 0 to full at 1: what it is
/// called, what its two ends read as, and where in a <see cref="SpaceBranding"/> it lives. A number travels
/// as its index in <see cref="All"/>, so <see cref="All"/> is append-only.
public sealed class LookNumber {
    #region Static Variables

    /// How strongly the Space's colors lie over the window.
    public static readonly LookNumber Strength = new(name: "strength", title: "Intensity",
        reading: look => look.BannerStrength, setting: (look, value) => look with { BannerStrength = value });

    /// How far the sidebar's colors fade behind its text.
    public static readonly LookNumber Fade = new(name: "fade", title: "Readability fade",
        reading: look => look.ReadabilityFade, setting: (look, value) => look with { ReadabilityFade = value });

    /// How strongly a folder's own color fills it.
    public static readonly LookNumber FolderColors = new(name: "folderColors", title: "Folder colors",
        reading: look => look.FolderColorIntensity, setting: (look, value) => look with { FolderColorIntensity = value });

    /// How strongly a grain lies over the sidebar.
    public static readonly LookNumber Texture = new(name: "texture", title: "Texture", noneTitle: "None", fullTitle: "Full",
        reading: look => look.TextureStrength, setting: (look, value) => look with { TextureStrength = value });

    /// Every number, in the order the sidebar's settings show them.
    public static IReadOnlyList<LookNumber> All { get; } = [Strength, Fade, FolderColors, Texture];

    #endregion

    #region Variables

    public string Name { get; }

    /// The number's name beside its slider.
    [Localized]
    public string Title { get; }

    /// What the number reads as at 0, or null where it reads as a percentage there too.
    [Localized]
    public string? NoneTitle { get; }

    /// What the number reads as at 1, or null where it reads as a percentage there too.
    [Localized]
    public string? FullTitle { get; }

    private readonly Func<SpaceBranding, double> reading;
    private readonly Func<SpaceBranding, double, SpaceBranding> setting;

    #endregion

    #region Constructors

    private LookNumber(string name, string title, Func<SpaceBranding, double> reading,
        Func<SpaceBranding, double, SpaceBranding> setting, string? noneTitle = null, string? fullTitle = null) {
        Name = name;
        Title = title;
        NoneTitle = noneTitle;
        FullTitle = fullTitle;
        this.reading = reading;
        this.setting = setting;
    }

    #endregion

    #region Actions - Lookup

    public static LookNumber? Named(string? name) => All.FirstOrDefault(number => number.Name == name);

    #endregion

    #region Actions - Looks

    /// The value `look` holds.
    internal double Value(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return reading(look);
    }

    /// `look` holding `value`.
    internal SpaceBranding Setting(SpaceBranding look, double value) {
        ArgumentNullException.ThrowIfNull(look);
        return setting(look, value);
    }

    #endregion
}
