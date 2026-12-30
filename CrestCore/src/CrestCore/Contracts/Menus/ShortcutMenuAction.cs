using CrestCore.Application;

namespace CrestCore.Contracts;

/// What the menu of a row in the shortcut settings does to the row's keys, as
/// the Mac's `BrowserShortcutRowMenu` offers it: clearing them and giving back
/// the default ones. `All` is append-only, since a row travels as its index.
public sealed class ShortcutMenuAction {
    #region Static Variables

    /// Leaves the row without keys, while it has some.
    public static readonly ShortcutMenuAction ClearShortcut = new(name: "clearShortcut", MenuLabel.ClearShortcut,
        symbol: "delete.left", allows: subject => subject.HasKeys, change: subject => subject.Clearing);

    /// Gives the row back its defaults, once a person chose otherwise.
    public static readonly ShortcutMenuAction ResetToDefault = new(name: "resetToDefault", MenuLabel.ResetToDefault,
        symbol: "arrow.counterclockwise", allows: subject => subject.IsCustomized, change: subject => subject.Resetting);

    public static IReadOnlyList<ShortcutMenuAction> All { get; } = [ClearShortcut, ResetToDefault];

    #endregion

    #region Variables

    /// The row's stable name.
    public string Name { get; }

    /// What the row is called.
    public MenuLabel Label { get; }

    /// The SF Symbol beside the row.
    public string Symbol { get; }

    /// Whether the row can run for the shortcut row as it stands now.
    private readonly Func<ShortcutMenuSubject, bool> allows;

    /// What choosing the row commits.
    private readonly Func<ShortcutMenuSubject, ShortcutIntent> change;

    #endregion

    #region Constructors

    private ShortcutMenuAction(string name, MenuLabel label, string symbol, Func<ShortcutMenuSubject, bool> allows,
        Func<ShortcutMenuSubject, ShortcutIntent> change) {
        Name = name;
        Label = label;
        Symbol = symbol;
        this.allows = allows;
        this.change = change;
    }

    #endregion

    #region Actions - Lookup

    public static ShortcutMenuAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion

    #region Actions - Menus

    /// The row for `subject`.
    internal MenuRow Row(ShortcutMenuSubject subject) => new MenuActionRow(Label.Plain(), new SymbolMenuIcon(Symbol),
        new ShortcutMenuChoice(subject.Command, this), allows(subject));

    /// Commits what choosing the row asks, while it can run for `subject`.
    internal void Run(ShortcutMenuSubject subject, CommandTurn turn) {
        if (allows(subject)) turn.Commit(change(subject));
    }

    #endregion
}
