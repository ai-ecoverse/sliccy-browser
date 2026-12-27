using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// A row of the menu of a window's sidebar selection: its label and symbol, whether it destroys
/// what it acts on, when the picks offer it, when it can run, what choosing
/// it does, and what the selection holds afterwards. A row that commits an
/// intent is enabled exactly when the session would take it, and a refusal
/// is announced, as the Mac shows it in the selection's message. `All` is
/// append-only, since a row travels as its index.
public sealed partial class SelectionMenuAction {
    #region Static Variables

    public static IReadOnlyList<SelectionMenuAction> All { get; }

    #endregion

    #region Variables

    /// The row's stable name.
    public string Name { get; }

    /// What the row is called, counting the picked tabs where it counts them.
    public MenuLabel Label { get; }

    /// What the row is called where the picks are folders that hold no tab,
    /// for a row such picks have too.
    private MenuLabel? EmptyLabel { get; }

    /// The SF Symbol beside the row.
    public string Symbol { get; }

    /// Whether choosing the row destroys what it acts on.
    public bool IsDestructive { get; }

    /// Whether the selection's menu holds the row.
    private readonly Func<SelectionMenuSubject, bool> offers;

    /// Whether the keyboard can run this action on a selection the menu omits it for.
    private readonly bool hasShortcut;

    /// Whether the row can run now.
    private readonly Func<SelectionMenuSubject, bool> allows;

    /// What choosing the row does, in the turn it was chosen in.
    private readonly Action<SelectionMenuSubject, CommandTurn> perform;

    #endregion

    #region Constructors

    /// Builds `All` once every partial file's rows have initialized, in the
    /// order the rows were added.
    static SelectionMenuAction() {
        All = [
            CopyLinks, Unpin, Pin, Unsave, Save, MoveToCurrentTabs, MoveToSavedTabs, NewGroup, NewCurrentTabsFolder,
            NewSavedFolder, SaveToSavedTabs, CombineInSplitView, SeparateSplits, KeepPagesLoaded, StopKeepingPagesLoaded,
            Duplicate, Unload, Archive, Delete, SelectAllTabs, SelectAllItems, DeselectAll
        ];
    }

    private SelectionMenuAction(string name, MenuLabel label, string symbol, Func<SelectionMenuSubject, bool> offers,
        Func<SelectionMenuSubject, bool> allows, Action<SelectionMenuSubject, CommandTurn> perform, bool isDestructive = false,
        bool hasShortcut = false, MenuLabel? emptyLabel = null) {
        Name = name;
        Label = label;
        EmptyLabel = emptyLabel;
        Symbol = symbol;
        IsDestructive = isDestructive;
        this.offers = offers;
        this.hasShortcut = hasShortcut;
        this.allows = allows;
        this.perform = perform;
    }

    #endregion

    #region Actions - Lookup

    public static SelectionMenuAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion

    #region Actions - Menus

    /// The row for `subject`, or null when its menu does not hold it.
    internal MenuRow? Row(SelectionMenuSubject subject) => offers(subject)
        ? new MenuActionRow(TitleOf(subject), new SymbolMenuIcon(Symbol),
            new SelectionMenuChoice(subject.WorkspaceId, subject.SpaceId, subject.Selection, this), allows(subject), IsDestructive)
        : null;

    /// What the row is called for `subject`: `EmptyLabel` in place of a count of none.
    private MenuTitle TitleOf(SelectionMenuSubject subject) =>
        subject.Count == 0 && EmptyLabel is { } empty ? empty.Plain() : Label.Counting(subject.Count);

    /// Whether the menu of `subject` holds the row enabled.
    internal bool IsEnabled(SelectionMenuSubject subject) => offers(subject) && allows(subject);

    /// Runs a shortcut action or an action still offered in the menu.
    /// A row the core would refuse now says why, which the window shows in the
    /// selection's message.
    internal void Run(SelectionMenuSubject subject, CommandTurn turn) {
        if (hasShortcut || offers(subject)) perform(subject, turn);
    }

    #endregion

    #region Actions - Catalog

    /// A row that clears the captured selection only after its dismissal
    /// commits. It dismisses with the intent `runs` makes in the turn the row
    /// was chosen in, such as one that offers Undo, or else with the `intent`
    /// that says whether the row is enabled. Picks that hold no tab have it
    /// only when `emptyLabel` names it for them.
    private static SelectionMenuAction Dismissing(string name, MenuLabel label, string symbol,
        Func<SelectionMenuSubject, SessionIntent> intent, bool isDestructive,
        Func<SelectionMenuSubject, CommandTurn, SessionIntent>? runs = null, MenuLabel? emptyLabel = null) =>
        new(name, label, symbol, subject => emptyLabel is not null || HoldsTabs(subject), subject => subject.Scope.Allows(intent(subject)), (subject, turn) => {
            var dismissing = runs is null ? intent(subject) : runs(subject, turn);
            var deselecting = new ClearSidebarSelection(subject.SpaceId, turn.Place.Context.SelectionRevision);
            turn.TryCommit(dismissing with { AfterDismissal = [deselecting, .. dismissing.AfterDismissal] }, announces: true);
        }, isDestructive, hasShortcut: true, emptyLabel);

    /// A row that commits the intent `intent` makes and then has the window
    /// select what `reselection` leaves, enabled when the session would take the
    /// intent.
    private static SelectionMenuAction Committing(string name, MenuLabel label, string symbol,
        Func<SelectionMenuSubject, SessionIntent> intent, SidebarReselection reselection,
        Func<SelectionMenuSubject, bool> offers, bool isDestructive = false, bool hasShortcut = false) =>
        new(name, label, symbol, offers, subject => subject.Scope.Allows(intent(subject)),
            (subject, turn) => {
                var before = turn.Mark();
                if (turn.TryCommit(intent(subject), announces: true)) reselection.Apply(turn, subject, before);
            },
            isDestructive, hasShortcut);

    /// A row that files the picks, or what `filed` takes of them, at the top
    /// level of `placement`'s section, keeping them selected.
    private static SelectionMenuAction Filing(string name, MenuLabel label, string symbol, TabPlacement placement,
        Func<SelectionMenuSubject, bool> offers, Func<SelectionMenuSubject, TabSelection>? filed = null) => Committing(name, label,
        symbol, subject => new FileTabs(subject.WorkspaceId, subject.WindowId, subject.SpaceId,
            filed is null ? subject.Selection : filed(subject), placement,
            FolderId: null, BeforeTabId: null, BeforeFolderId: null, LeavesSplits: false),
        SidebarReselection.Items, offers);

    /// A row that files the picks, or their tabs alone where `kind` holds no
    /// folders, into a new folder of `kind` at the top level of `placement`'s
    /// section, keeps them selected, opens the saved
    /// tabs when `opensSavedTabs` so the name never edits out of sight, and
    /// starts renaming the folder.
    private static SelectionMenuAction MakingFolder(string name, MenuLabel label, string symbol, TabPlacement placement,
        FolderKind kind, bool opensSavedTabs, Func<SelectionMenuSubject, bool> offers) {
        SessionIntent Making(SelectionMenuSubject subject, Guid folderId, NewFolderTitles? titles) => new FolderTabs(subject.WorkspaceId,
            subject.WindowId, subject.SpaceId, folderId, kind.HoldsFolders ? subject.Selection : subject.Tabs, placement,
            kind.NewTitleIn(titles), kind.IsGroup);
        return new(name, label, symbol, offers, subject => subject.Scope.Allows(Making(subject, MenuSpace.CheckIds.Next(), titles: null)),
            (subject, turn) => {
                var before = turn.Mark();
                var folderId = turn.App.Ids.Next();
                if (!turn.TryCommit(Making(subject, folderId, turn.Place.Context.FolderTitles), announces: true)) return;
                SidebarReselection.Items.Apply(turn, subject, before);
                if (opensSavedTabs)
                    turn.TryCommit(new ExpandSavedTabs(subject.WorkspaceId, subject.SpaceId, IsExpanded: true), announces: false);
                turn.Request(new BeginFolderRename(subject.SpaceId, folderId));
            });
    }

    /// A row that asks the platform for the action `action` makes in the
    /// turn the row was chosen in.
    private static SelectionMenuAction Requesting(string name, MenuLabel label, string symbol,
        Func<SelectionMenuSubject, CommandTurn, PlatformAction> action, Func<SelectionMenuSubject, bool> offers) =>
        new(name, label, symbol, offers, _ => true, (subject, turn) => turn.Request(action(subject, turn)));

    /// Whether the picks hold a tab, on its own or in a picked folder.
    private static bool HoldsTabs(SelectionMenuSubject subject) => subject.Count > 0;

    /// Whether the picks are tabs alone, whose menu offers what a folder
    /// cannot be part of.
    private static bool HoldsTabsAlone(SelectionMenuSubject subject) => !subject.HoldsFolders;

    #endregion
}
