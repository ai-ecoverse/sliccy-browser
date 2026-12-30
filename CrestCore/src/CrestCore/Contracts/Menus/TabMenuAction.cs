using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// A row of a tab's menu: its label and symbol, whether it destroys what it acts on,
/// when the tab offers it, when it can run, and what choosing it does. A row
/// that commits an intent is enabled exactly when the session would take
/// that intent. `All` is append-only, since a row travels as its index.
public sealed partial class TabMenuAction {
    #region Static Variables

    public static IReadOnlyList<TabMenuAction> All { get; }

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

    /// The command that does the same to the tab a window shows, or null.
    private readonly BrowserCommand? command;

    /// Whether the tab's menu holds the row.
    private readonly Func<TabMenuSubject, bool> offers;

    /// Whether the row can run now.
    private readonly Func<TabMenuSubject, bool> allows;

    /// What choosing the row does, in the turn it was chosen in.
    private readonly Action<TabMenuSubject, CommandTurn> perform;

    #endregion

    #region Constructors

    /// Builds `All` once every partial file's rows have initialized, in the
    /// order the rows were added.
    static TabMenuAction() {
        All = [
            StopSharing, CopyLinkUrl, Rename, ReplaceWithCurrentUrl, ReturnToSavedUrl, PullNewIcon, ClearIcon, ChangeIcon,
            Pin, Unpin, Unsave, Save, NewGroup, NewFolder, RemoveFromFolder, RemoveFromGroup, SaveToSavedTabs, MoveToCurrentTabs,
            SplitWithCurrentTab, MoveLeft, MoveRight, RemoveFromSplit, KeepLoaded, StopKeepingLoaded, Unload, PutPageAway,
            Duplicate, Close, Delete, AddToSelection, SelectAllTabs, NewSavedFolder, PinnedTabsFull, Select,
            EditUrl
        ];
    }

    private TabMenuAction(string name, MenuLabel label, string symbol, Func<TabMenuSubject, bool> offers,
        Func<TabMenuSubject, bool> allows, Action<TabMenuSubject, CommandTurn> perform, bool isDestructive = false,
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

    public static TabMenuAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion

    #region Actions - Menus

    /// The row for `subject`, or null when its menu does not hold it.
    internal MenuRow? Row(TabMenuSubject subject) => offers(subject)
        ? new MenuActionRow(Label.Plain(), new SymbolMenuIcon(Symbol),
            new TabMenuChoice(subject.WorkspaceId, subject.SpaceId, subject.Tab.Id, this, subject.IsNativeResident),
            allows(subject), IsDestructive, subject.Scope.Keys(command, subject.Tab.Id))
        : null;

    /// Does what choosing the row asks, when `subject`'s menu still holds it
    /// enabled.
    internal void Run(TabMenuSubject subject, CommandTurn turn) {
        if (offers(subject) && allows(subject)) perform(subject, turn);
    }

    #endregion

    #region Actions - Catalog

    /// A row that commits the intent `intent` makes, enabled when `enables`
    /// holds and the session would take it. A refusal changes nothing, as the
    /// Mac's sidebar leaves one unsaid.
    private static TabMenuAction Committing(string name, MenuLabel label, string symbol,
        Func<TabMenuSubject, IIdSource, SessionIntent> intent, Func<TabMenuSubject, bool>? offers = null,
        Func<TabMenuSubject, bool>? enables = null, bool isDestructive = false, BrowserCommand? command = null) {
        var enabled = enables ?? Always;
        return new(name, label, symbol, offers ?? Always,
            subject => enabled(subject) && subject.Scope.Allows(intent(subject, MenuSpace.CheckIds)),
            (subject, turn) => turn.TryCommit(intent(subject, turn.App.Ids), announces: false), isDestructive, command);
    }

    /// A destructive row that commits the intent `intent` makes once the
    /// tab's page agrees to go, enabled while the session would take it.
    private static TabMenuAction Dismissing(string name, MenuLabel label, string symbol,
        Func<TabMenuSubject, SessionIntent> intent, Func<TabMenuSubject, bool> offers, BrowserCommand? command = null) =>
        new(name, label, symbol, offers, subject => subject.Scope.Allows(intent(subject)),
            (subject, turn) => turn.TryCommit(intent(subject), announces: false),
            isDestructive: true, command);

    /// A row that asks the platform for the action `action` makes.
    private static TabMenuAction Requesting(string name, MenuLabel label, string symbol,
        Func<TabMenuSubject, PlatformAction> action, Func<TabMenuSubject, bool>? offers = null,
        Func<TabMenuSubject, bool>? enables = null, BrowserCommand? command = null) =>
        new(name, label, symbol, offers ?? Always, enables ?? Always, (subject, turn) => turn.Request(action(subject)), command: command);

    /// A row that moves the tab to the top level of `placement`'s section.
    private static TabMenuAction Moving(string name, MenuLabel label, string symbol, TabPlacement placement,
        Func<TabMenuSubject, bool> offers, Func<TabMenuSubject, bool>? enables = null, BrowserCommand? command = null) =>
        Committing(name, label, symbol,
            (subject, _) => new MoveTab(subject.WorkspaceId, subject.SpaceId, subject.Tab.Id, placement, FolderId: null,
                BeforeTabId: null, LeavesSplit: false, subject.WindowId),
            offers, enables, command: command);

    private static bool Always(TabMenuSubject subject) => true;

    #endregion
}
