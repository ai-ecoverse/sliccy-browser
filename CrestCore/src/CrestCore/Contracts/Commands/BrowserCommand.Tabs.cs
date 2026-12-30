using CrestCore.Application;
using CrestCore.Domain;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand NewTab = new(Kinds.NewTab, name: "newTab", CommandSection.Tabs,
        title: "New Tab", symbol: "plus", shortcuts: Everywhere(Character("t", Command)), offersInPalette: false,
        reservedFromPages: true, managesPalette: true, summary: "Opens a new tab in this Space.",
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new OpenNewTabPalette()));

    public static readonly BrowserCommand CloseTabOrWindow = new(Kinds.CloseTabOrWindow, name: "closeTabOrWindow",
        CommandSection.Tabs, title: "Close Current Tab or Window", symbol: "xmark.square",
        shortcuts: Everywhere(Character("w", Command)), searchTerms: "close archive current tab window",
        reservedFromPages: true, managesPalette: true, closesFront: true, withoutWindow: CommandReach.OwnWindow,
        needs: [CommandNeed.Closable], faced: ClosingFace,
        agents: AgentAccess.NotOffered,
        perform: CloseShownTabOrWindow);

    public static readonly BrowserCommand ToggleSelectedTabPinned = new(Kinds.ToggleSelectedTabPinned,
        name: "toggleSelectedTabPinned", CommandSection.Tabs, title: "Pin or Unpin Current Tab", symbol: "pin",
        shortcuts: Everywhere(Character("d", Command)), searchTerms: "favorite bookmark pin unpin",
        menuTitle: "Pin or Unpin Tab", needs: [CommandNeed.PageTab, CommandNeed.PinnedRoom],
        whenPageUsesKeys: ShortcutPreference.UseBoth,
        formerNames: ["pinTab"],
        tags: [CommandTag.Organizing],
        faced: PinningFace,
        agents: AgentAccess.Offered,
        perform: turn => {
            if (turn.Place.ShownSpace is { } space && turn.Place.ShownTab is { } tab)
                turn.TryCommit(new TogglePin(turn.Place.WorkspaceId, space.Id, tab.Id, turn.WindowId), announces: true);
        });

    // It came after people could customize, so it waits for the keys a person chooses.
    public static readonly BrowserCommand ToggleSelectedTabSaved = new(Kinds.ToggleSelectedTabSaved,
        name: "toggleSelectedTabSaved", CommandSection.Tabs, title: "Save or Unsave Current Tab", symbol: "bookmark",
        searchTerms: "saved tabs keep bookmark unsave current", menuTitle: "Save or Unsave Tab",
        needs: [CommandNeed.PageTab],
        whenPageUsesKeys: ShortcutPreference.UseBoth,
        formerNames: ["saveTab"],
        tags: [CommandTag.Organizing],
        faced: SavingFace,
        agents: AgentAccess.Offered,
        perform: turn => {
            if (turn.Place.Workspace is not { } workspace || turn.Place.ShownSpace is not { } space
                || turn.Place.ShownTab is not { } tab) return;
            var destination = tab.Placement == TabPlacement.Saved ? TabPlacement.Current : TabPlacement.Saved;
            turn.TryCommit(new MoveTab(workspace.WorkspaceId, space.Id, tab.Id, destination, FolderId: null, BeforeTabId: null,
                LeavesSplit: false), announces: false);
        });

    public static readonly BrowserCommand DuplicateTab = new(Kinds.DuplicateTab, name: "duplicateTab", CommandSection.Tabs,
        title: "Duplicate Tab", symbol: "plus.square.on.square",
        needs: [CommandNeed.PageTab],
        agents: AgentAccess.Offered,
        perform: turn => {
            if (turn.WindowId is { } windowId && turn.Place.ShownSpace is { } space && turn.Place.ShownTab is { } tab)
                turn.TryCommit(new DuplicateTab(turn.Place.WorkspaceId, windowId, space.Id, tab.Id, Placement: null, Shows: !turn.Caller.IsAgent),
                    announces: false);
        });

    public static readonly BrowserCommand ReopenClosedTab = new(Kinds.ReopenClosedTab, name: "reopenClosedTab",
        CommandSection.Tabs, title: "Reopen Last Closed Tab", symbol: "arrow.uturn.backward",
        shortcuts: Everywhere(Character("t", Command | Shift)), menuTitle: "Reopen Closed Tab", paletteRest: 2,
        needs: [CommandNeed.ClosedTab], reservedFromPages: true,
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId && turn.Place.ShownSpace is { } space)
                turn.TryCommit(new ReopenClosedTab(turn.Place.WorkspaceId, windowId, space.Id), announces: false);
        });

    // The Mac gives ⌘E to opening extensions and moves archiving a modifier up.
    public static readonly BrowserCommand ArchiveTab = new(Kinds.ArchiveTab, name: "archiveTab", CommandSection.Tabs,
        title: "Archive Tab", symbol: "archivebox",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("e", Command | Shift)),
            new(DevicePlatform.Mobile, Character("e", Command)),
            new(DevicePlatform.Windows, Character("e", Command | Shift))
        ],
        needs: [CommandNeed.PageTab, CommandNeed.CurrentTab],
        tags: [CommandTag.CleanUp],
        agents: AgentAccess.Offered,
        perform: turn => {
            if (turn.WindowId is { } windowId && turn.Place.ShownSpace is { } space && turn.Place.ShownTab is { } tab)
                turn.TryCommit(new CloseTab(turn.Place.WorkspaceId, windowId, space.Id, tab.Id), announces: false);
        });

    // Clear keeps the tab the window shows. It is still stored under the name
    // it had when it cleared every open tab, since overrides are keyed by it.
    public static readonly BrowserCommand ClearOtherTabs = new(Kinds.ClearOtherTabs, name: "clearUnpinnedTabs",
        CommandSection.Tabs, title: "Clear Other Tabs", symbol: "sparkles",
        shortcuts: Everywhere(Character("k", Command | Shift)), searchTerms: "clean archive unpinned open tabs",
        tags: [CommandTag.CleanUp],
        needs: [CommandNeed.Unlocked, CommandNeed.OtherTabsToClear],
        agents: AgentAccess.AsksEachTime,
        perform: turn => ClearTabs(turn, turn.Place.ShownTab?.Id));

    // Clear with Option: it archives the shown tab too.
    public static readonly BrowserCommand ClearAllTabs = new(Kinds.ClearAllTabs, name: "clearAllTabs", CommandSection.Tabs,
        title: "Clear All Tabs", symbol: "xmark.bin",
        shortcuts: [.. DevicePlatform.All.Select(platform =>
            new ShortcutDefault(platform, Character("k", Command | Shift | Option)))],
        searchTerms: "clean archive unpinned open tabs every current", optionAlternate: true,
        tags: [CommandTag.CleanUp],
        needs: [CommandNeed.Unlocked, CommandNeed.TabsToClear],
        agents: AgentAccess.AsksEachTime,
        perform: turn => ClearTabs(turn, keptTabId: null));

    // A pinned or saved tab that has wandered goes back to its saved address.
    // Pages report navigations without republishing the window, so the
    // platform checks the live tab. It came after people could customize, so
    // it waits for the keys a person chooses.
    public static readonly BrowserCommand ReturnToSavedAddress = new(Kinds.ReturnToSavedAddress,
        name: "returnToSavedAddress", CommandSection.Tabs, title: "Return to Saved URL", symbol: "arrow.uturn.backward",
        searchTerms: "reset tab original pinned saved home address",
        needs: [CommandNeed.SavedAddress, CommandNeed.AwayFromSavedAddress],
        whenPageUsesKeys: ShortcutPreference.UseBoth, waitsInPaletteUntilAvailable: true,
        agents: AgentAccess.NotOffered,
        perform: ReturnSelectedTabToSavedAddress);

    // Windows' browsers move between tabs with Ctrl+PgUp and Ctrl+PgDn.
    public static readonly BrowserCommand PreviousTab = new(Kinds.PreviousTab, name: "previousTab", CommandSection.Tabs,
        title: "Previous Tab", symbol: "chevron.up",
        shortcuts: ElseOnWindows(Special(ShortcutSpecialKey.UpArrow, Command | Option), Special(ShortcutSpecialKey.PageUp, Command)),
        alternates: [new(DevicePlatform.Mobile, Character("[", Command | Shift))],
        searchTerms: "switch cycle tabs up down arrow", reservedFromPages: true, repeatsWhileHeld: true,
        needs: [CommandNeed.OtherTab],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) turn.Commit(new ShowAdjacentTab(windowId, AdjacentDirection.Previous));
        });

    public static readonly BrowserCommand NextTab = new(Kinds.NextTab, name: "nextTab", CommandSection.Tabs,
        title: "Next Tab", symbol: "chevron.down",
        shortcuts: ElseOnWindows(Special(ShortcutSpecialKey.DownArrow, Command | Option), Special(ShortcutSpecialKey.PageDown, Command)),
        alternates: [new(DevicePlatform.Mobile, Character("]", Command | Shift))],
        searchTerms: "switch cycle tabs up down arrow", reservedFromPages: true, repeatsWhileHeld: true,
        needs: [CommandNeed.OtherTab],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) turn.Commit(new ShowAdjacentTab(windowId, AdjacentDirection.Next));
        });

    // The Mac's ⌃Tab is Ctrl+Tab on Windows, whose Windows key and Tab is the system's.
    public static readonly BrowserCommand MostRecentTab = new(Kinds.MostRecentTab, name: "mostRecentTab",
        CommandSection.Tabs, title: "Most Recent Tab", symbol: "arrow.left.arrow.right",
        shortcuts: ElseOnWindows(Special(ShortcutSpecialKey.Tab, Control), Special(ShortcutSpecialKey.Tab, Command)),
        searchTerms: "toggle recent switch tabs", reservedFromPages: true, recentTabDirection: AdjacentDirection.Next,
        repeatsWhileHeld: true,
        needs: [CommandNeed.RecentTab],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) turn.Commit(new ShowMostRecentTab(windowId));
        });

    public static readonly BrowserCommand MostRecentTabBackward = new(Kinds.MostRecentTabBackward,
        name: "mostRecentTabBackward", CommandSection.Tabs, title: "Most Recent Tab Backward",
        symbol: "arrow.left.arrow.right",
        shortcuts: [
            .. ApplePlatforms.Select(platform =>
                new ShortcutDefault(platform, Special(ShortcutSpecialKey.Tab, Control | Shift))),
            new(DevicePlatform.Windows, Special(ShortcutSpecialKey.Tab, Command | Shift))
        ],
        searchTerms: "toggle recent switch tabs oldest back", reservedFromPages: true,
        recentTabDirection: AdjacentDirection.Previous, repeatsWhileHeld: true,
        needs: [CommandNeed.RecentTab],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) turn.Commit(new ShowLeastRecentTab(windowId));
        });

    public static readonly BrowserCommand SelectTab1 = SelectingTab(name: "selectTab1", number: 1);
    public static readonly BrowserCommand SelectTab2 = SelectingTab(name: "selectTab2", number: 2);
    public static readonly BrowserCommand SelectTab3 = SelectingTab(name: "selectTab3", number: 3);
    public static readonly BrowserCommand SelectTab4 = SelectingTab(name: "selectTab4", number: 4);
    public static readonly BrowserCommand SelectTab5 = SelectingTab(name: "selectTab5", number: 5);
    public static readonly BrowserCommand SelectTab6 = SelectingTab(name: "selectTab6", number: 6);
    public static readonly BrowserCommand SelectTab7 = SelectingTab(name: "selectTab7", number: 7);
    public static readonly BrowserCommand SelectTab8 = SelectingTab(name: "selectTab8", number: 8);
    public static readonly BrowserCommand SelectTab9 = SelectingTab(name: "selectTab9", number: 9);

    #endregion

    #region Actions - Faces

    /// Where the last tab keeps its window, the command only ever closes tabs.
    private static CommandFace? ClosingFace(CommandPlace place) => place.App.Device.Platform.Tabs.ClosesWindowWithLastTab ? null
        : new(new MenuLabelTitle(MenuLabel.CloseTab), CloseTabOrWindow.Symbol);

    /// Pin or Unpin Tab as the shown tab's own menu names it.
    private static CommandFace? PinningFace(CommandPlace place) => place.ShownTab is not { } tab ? null
        : tab.IsPinned ? new(TabMenuAction.Unpin, isOn: true)
        : new(place.Obstacle(ToggleSelectedTabPinned) is PinnedTabsFull ? TabMenuAction.PinnedTabsFull : TabMenuAction.Pin, isOn: false);

    /// Save or Unsave Tab as the shown tab's own menu names it.
    private static CommandFace? SavingFace(CommandPlace place) => place.ShownTab is not { } tab ? null
        : tab.Placement == TabPlacement.Saved ? new(TabMenuAction.Unsave, isOn: true) : new(TabMenuAction.Save, isOn: false);

    #endregion

    #region Actions - Tabs

    /// ⌘1–⌘9 select the Nth stop of the shown Space's sidebar.
    private static BrowserCommand SelectingTab(string name, int number) => new(Kinds.SelectNumbered, name, CommandSection.Tabs,
        title: "Select Tab %lld", symbol: "square.on.square",
        needs: [CommandNeed.TabAt(number)],
        agents: AgentAccess.NotOffered,
        perform: turn => NumberedSelectionTarget.Tab.Select(turn, number),
        shortcuts: Everywhere(Character(Digit(number), Command)),
        selects: NumberedSelectionTarget.Tab, number: number, offersInPalette: false, whenPageUsesKeys: ShortcutPreference.UseBoth,
        standsInLayout: false);

    /// Closes the first thing in front of the tab that closes, or else the
    /// shown tab as its section closes one, or requests `CloseHostWindow` when
    /// `TabDismissalAction` says only the window is left or no Space or tab is
    /// shown.
    private static void CloseShownTabOrWindow(CommandTurn turn) {
        if (turn.Place.InFront.Select(front => front.Closing).OfType<PlatformAction>().FirstOrDefault() is { } closing) {
            turn.Request(closing);
            return;
        }
        if (turn.Place.Window is not { } window || turn.Place.Workspace is not { } workspace || turn.Place.ShownSpace is not { } space
            || turn.Place.ShownTab is not { } tab || turn.Place.ClosingLeavesOnlyTheWindow) {
            turn.Request(new CloseHostWindow());
            return;
        }
        turn.TryCommit(new CloseTab(workspace.WorkspaceId, window.Id, space.Id, tab.Id), announces: false);
    }

    /// Archives the shown Space's open tabs, all but `keptTabId` and its split
    /// when it names one, and offers to bring them back.
    private static void ClearTabs(CommandTurn turn, Guid? keptTabId) {
        if (turn.WindowId is not { } windowId || turn.Place.ShownSpace is not { } space) return;
        turn.TryCommit(new ClearCurrentTabs(turn.Place.WorkspaceId, windowId, space.Id, turn.NextId(), keptTabId), announces: false);
    }

    /// Returns a saved or pinned tab that has wandered back to its saved
    /// address, loading it in the hosted page when one is open. A platform
    /// that hosts its pages itself does both.
    private static void ReturnSelectedTabToSavedAddress(CommandTurn turn) {
        if (turn.Place.Workspace is not { } workspace || turn.Place.ShownSpace is not { } space
            || turn.Place.ShownTab is not { SavedAddress: { } savedUrl } tab) {
            return;
        }
        if (!turn.App.Device.Platform.Tabs.ManagesTabPageResidency) {
            turn.Request(new ReturnHostTabToSavedAddress(space.Id, tab.Id));
            return;
        }
        if (!turn.TryCommit(new ReturnToSavedAddress(workspace.WorkspaceId, space.Id, tab.Id), announces: false)) return;
        if (turn.Place.ShownPage is { } page && page.TabId == tab.Id && page.Live.PendingUrl != savedUrl
            && turn.App.Pages.Shown(page.Page) is { } hosting && hosting.ProfileId == page.ProfileId) {
            turn.Commit(new LoadAddress(page.Id, savedUrl));
        }
    }

    #endregion
}
