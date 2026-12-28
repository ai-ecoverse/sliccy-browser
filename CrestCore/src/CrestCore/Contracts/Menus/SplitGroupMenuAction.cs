using CrestCore.Application;

namespace CrestCore.Contracts;

/// A row of the menu of a split as a whole: naming and coloring the
/// split, and the two ways it ends. What belongs to one card is on that
/// card's own tab menu. `All` is append-only, since a row travels as its
/// index.
public sealed class SplitGroupMenuAction {
    #region Static Variables

    public static readonly SplitGroupMenuAction Rename = Requesting(name: "rename", MenuLabel.RenameSplitView, symbol: "pencil",
        subject => new BeginSplitGroupRename(subject.SpaceId, subject.GroupId));

    public static readonly SplitGroupMenuAction ChangeIcon = Requesting(name: "changeIcon", MenuLabel.ChangeIcon,
        symbol: "face.smiling", subject => new PickSplitGroupIcon(subject.SpaceId, subject.GroupId));

    public static readonly SplitGroupMenuAction ChangeColor = Requesting(name: "changeColor", MenuLabel.ChangeColor,
        symbol: "paintpalette", subject => new PickSplitGroupColor(subject.SpaceId, subject.GroupId));

    /// Ends the split, keeping its tabs.
    public static readonly SplitGroupMenuAction SeparateAllTabs = Committing(name: "separateAllTabs", MenuLabel.SeparateAllTabs,
        symbol: "rectangle.split.2x1.slash", subject => new DissolveSplit(subject.WorkspaceId, subject.SpaceId, subject.GroupId),
        offers: _ => true, BrowserCommand.SeparateSplitTabs);

    /// Archives the tabs of a split of the open tabs, once their pages agree
    /// to go.
    public static readonly SplitGroupMenuAction CloseSplit = new(name: "closeSplit", MenuLabel.CloseSplit, symbol: "xmark",
        offers: subject => subject.IsOpen, allows: subject => subject.Scope.Allows(Closing(subject)),
        perform: (subject, turn) => turn.TryCommit(Closing(subject), announces: false),
        isDestructive: true);

    /// Starts picking with the split picked, where the surface that shows the
    /// menu picks by tapping. Picking one of its tabs picks them all.
    public static readonly SplitGroupMenuAction Select = Requesting(name: "select", MenuLabel.Select, symbol: "checkmark.circle",
        subject => new AddTabToSidebarSelection(subject.SpaceId, subject.Members[0]), offers: subject => subject.Surface.StartsPicking);

    public static IReadOnlyList<SplitGroupMenuAction> All { get; } =
        [Rename, ChangeIcon, ChangeColor, SeparateAllTabs, CloseSplit, Select];

    #endregion

    #region Variables

    /// The row's stable name.
    public string Name { get; }

    /// What the row is called.
    public MenuLabel Label { get; }

    /// The SF Symbol beside the row.
    public string Symbol { get; }

    /// Whether choosing the row destroys what it acts on.
    public bool IsDestructive { get; }

    /// The command that does the same to the split a window shows, or null.
    private readonly BrowserCommand? command;

    /// Whether the split's menu holds the row.
    private readonly Func<SplitGroupMenuSubject, bool> offers;

    /// Whether the row can run now.
    private readonly Func<SplitGroupMenuSubject, bool> allows;

    /// What choosing the row does, in the turn it was chosen in.
    private readonly Action<SplitGroupMenuSubject, CommandTurn> perform;

    #endregion

    #region Constructors

    private SplitGroupMenuAction(string name, MenuLabel label, string symbol, Func<SplitGroupMenuSubject, bool> offers,
        Func<SplitGroupMenuSubject, bool> allows, Action<SplitGroupMenuSubject, CommandTurn> perform, bool isDestructive,
        BrowserCommand? command = null) {
        Name = name;
        Label = label;
        Symbol = symbol;
        IsDestructive = isDestructive;
        this.offers = offers;
        this.allows = allows;
        this.perform = perform;
        this.command = command;
    }

    #endregion

    #region Actions - Lookup

    public static SplitGroupMenuAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion

    #region Actions - Menus

    /// The row for `subject`, or null when its menu does not hold it.
    internal MenuRow? Row(SplitGroupMenuSubject subject) => offers(subject)
        ? new MenuActionRow(Label.Plain(), new SymbolMenuIcon(Symbol),
            new SplitGroupMenuChoice(subject.WorkspaceId, subject.SpaceId, subject.GroupId, this), allows(subject), IsDestructive,
            subject.Scope.Keys(command, subject.Members))
        : null;

    /// Does what choosing the row asks, when `subject`'s menu still holds it
    /// enabled.
    internal void Run(SplitGroupMenuSubject subject, CommandTurn turn) {
        if (offers(subject) && allows(subject)) perform(subject, turn);
    }

    #endregion

    #region Actions - Catalog

    /// A row that asks the platform for the action `action` makes, in every
    /// split's menu unless `offers` says which.
    private static SplitGroupMenuAction Requesting(string name, MenuLabel label, string symbol,
        Func<SplitGroupMenuSubject, PlatformAction> action, Func<SplitGroupMenuSubject, bool>? offers = null) =>
        new(name, label, symbol, offers ?? (_ => true), _ => true, (subject, turn) => turn.Request(action(subject)),
            isDestructive: false);

    /// A row that commits the intent `intent` makes, enabled while the
    /// session would take it.
    private static SplitGroupMenuAction Committing(string name, MenuLabel label, string symbol,
        Func<SplitGroupMenuSubject, SessionIntent> intent, Func<SplitGroupMenuSubject, bool> offers,
        BrowserCommand command) =>
        new(name, label, symbol, offers, subject => subject.Scope.Allows(intent(subject)),
            (subject, turn) => turn.TryCommit(intent(subject), announces: false), isDestructive: false, command);

    /// Archives the split's tabs.
    private static CloseTabs Closing(SplitGroupMenuSubject subject) =>
        new(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Selection);

    #endregion
}
