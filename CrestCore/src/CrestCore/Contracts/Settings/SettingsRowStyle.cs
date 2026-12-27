namespace CrestCore.Contracts;

/// How a Settings row is drawn around its control, where a platform draws
/// rows more than one way. A style travels as its index in `All`, so `All` is
/// append-only.
public sealed class SettingsRowStyle {
    #region Static Variables

    /// A row as the platform's own form draws it.
    public static readonly SettingsRowStyle Plain = new(name: "plain", showsReset: false, isSpaceChoice: false);

    /// A row that keeps the place of its reset beside its title, as the Mac's
    /// `CrestSettingRow` does.
    public static readonly SettingsRowStyle Resettable = new(name: "resettable", showsReset: true, isSpaceChoice: false);

    /// A menu of what one Space chooses for itself, each option words alone,
    /// which a touch screen draws as a wider menu that puts the keyboard away.
    public static readonly SettingsRowStyle SpaceChoice = new(name: "spaceChoice", showsReset: false, isSpaceChoice: true);

    public static IReadOnlyList<SettingsRowStyle> All { get; } = [Plain, Resettable, SpaceChoice];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether the row keeps a place for its reset, shown or not.
    public bool ShowsReset { get; }

    /// Whether the row is drawn as a Space's own choice.
    public bool IsSpaceChoice { get; }

    #endregion

    #region Constructors

    private SettingsRowStyle(string name, bool showsReset, bool isSpaceChoice) {
        Name = name;
        ShowsReset = showsReset;
        IsSpaceChoice = isSpaceChoice;
    }

    #endregion

    #region Actions - Lookup

    public static SettingsRowStyle? Named(string? name) => All.FirstOrDefault(style => style.Name == name);

    #endregion
}
