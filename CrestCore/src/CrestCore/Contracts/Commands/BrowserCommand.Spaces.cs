using CrestCore.Application;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand PreviousSpace = new(Kinds.PreviousSpace, name: "previousSpace",
        CommandSection.Spaces, title: "Previous Space", symbol: "chevron.backward.2",
        shortcuts: Everywhere(Special(ShortcutSpecialKey.LeftArrow, Command | Option)),
        searchTerms: "switch cycle spaces left right arrow", whenPageUsesKeys: ShortcutPreference.PreferCrest,
        spaceDirection: AdjacentDirection.Previous, repeatsWhileHeld: true,
        needs: [CommandNeed.OtherSpace],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) MoveSpace(turn, new ShowAdjacentSpace(windowId, AdjacentDirection.Previous));
        });

    public static readonly BrowserCommand NextSpace = new(Kinds.NextSpace, name: "nextSpace", CommandSection.Spaces,
        title: "Next Space", symbol: "chevron.forward.2",
        shortcuts: Everywhere(Special(ShortcutSpecialKey.RightArrow, Command | Option)),
        searchTerms: "switch cycle spaces left right arrow", whenPageUsesKeys: ShortcutPreference.PreferCrest,
        spaceDirection: AdjacentDirection.Next, repeatsWhileHeld: true,
        needs: [CommandNeed.OtherSpace],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.WindowId is { } windowId) MoveSpace(turn, new ShowAdjacentSpace(windowId, AdjacentDirection.Next));
        });

    /// Lays every Space out as a card over the window, or takes them away
    /// while they show.
    public static readonly BrowserCommand ShowSpaces = new(Kinds.ShowSpaces, name: "showSpaces", CommandSection.Spaces,
        title: "Show Spaces", symbol: "rectangle.split.3x1",
        shortcuts: Everywhere(Character("s", Command | Option)),
        searchTerms: "space manager arrange order move tabs folders between spaces board cards",
        supportedOn: platform => platform.SupportsSpaceManager, needs: [CommandNeed.Space],
        shortTitle: "Space Manager", summary: "Lays every Space out over the window.", formerNames: ["spaceManager"],
        tags: [CommandTag.Organizing],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.Window is { } window) turn.Commit(new PresentSpaceManager(window.Id, !window.ShowsSpaceManager));
        });

    public static readonly BrowserCommand SelectSpace1 = SelectingSpace(name: "selectSpace1", number: 1);
    public static readonly BrowserCommand SelectSpace2 = SelectingSpace(name: "selectSpace2", number: 2);
    public static readonly BrowserCommand SelectSpace3 = SelectingSpace(name: "selectSpace3", number: 3);
    public static readonly BrowserCommand SelectSpace4 = SelectingSpace(name: "selectSpace4", number: 4);
    public static readonly BrowserCommand SelectSpace5 = SelectingSpace(name: "selectSpace5", number: 5);
    public static readonly BrowserCommand SelectSpace6 = SelectingSpace(name: "selectSpace6", number: 6);
    public static readonly BrowserCommand SelectSpace7 = SelectingSpace(name: "selectSpace7", number: 7);
    public static readonly BrowserCommand SelectSpace8 = SelectingSpace(name: "selectSpace8", number: 8);
    public static readonly BrowserCommand SelectSpace9 = SelectingSpace(name: "selectSpace9", number: 9);

    #endregion

    #region Actions - Spaces

    /// Commits `intent`, which moves the window to another Space. Where a
    /// Space shortcut shows a hidden sidebar for a moment, the window is asked
    /// to once keys moved it to another Space than before.
    internal static void MoveSpace(CommandTurn turn, WindowIntent intent) {
        if (turn.Place.Window is not { } window) return;
        var before = window.ShownSpaceId;
        turn.Commit(intent);
        if (turn.Place.Context.FromKeys && window.ShownSpaceId is var after && after != before
            && turn.App.Device.Platform.Sidebar.RevealsOnSpaceShortcut)
            turn.Request(new ShowSpaceForShortcut(after));
    }

    /// ⌃1–⌃9 select the Nth Space; on Windows, whose Windows key and a number
    /// opens a taskbar app, Alt+1–Alt+9.
    private static BrowserCommand SelectingSpace(string name, int number) => new(Kinds.SelectNumbered, name,
        CommandSection.Spaces, title: "Select Space %lld", symbol: "rectangle.3.group",
        needs: [CommandNeed.SpaceAt(number)],
        agents: AgentAccess.NotOffered,
        perform: turn => NumberedSelectionTarget.Space.Select(turn, number),
        shortcuts: ElseOnWindows(Character(Digit(number), Control), Character(Digit(number), Option)),
        selects: NumberedSelectionTarget.Space, number: number,
        offersInPalette: false, whenPageUsesKeys: ShortcutPreference.PreferCrest, standsInLayout: false);

    #endregion
}
