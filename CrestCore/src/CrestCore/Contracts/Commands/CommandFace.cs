namespace CrestCore.Contracts;

/// What a command is called and drawn with where it is asked, while that
/// follows what the window shows, and whether what it turns on or off is on.
/// `Runs` is the command it runs now, for one that stands for several.
internal sealed record CommandFace(MenuTitle Title, string Symbol, bool? IsOn = null, BrowserCommand? Runs = null) {
    #region Constructors

    /// The command wearing `row`'s title and symbol, as the tab's own menu does.
    internal CommandFace(TabMenuAction row, bool isOn) : this(new MenuLabelTitle(row.Label), row.Symbol, isOn) { }

    /// The command wearing the title and symbol of `command`, which it runs.
    internal CommandFace(BrowserCommand command) : this(new MenuCommandTitle(command), command.Symbol, Runs: command) { }

    #endregion
}
