using CrestCore.Application;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand SplitWithNextTab = new(Kinds.SplitWithNextTab, name: "splitWithNextTab",
        CommandSection.SplitView, title: "Split With Next Tab", symbol: "rectangle.split.2x1",
        searchTerms: "split view cards side by side columns",
        needs: [CommandNeed.SplitCandidate],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.Window is { } window && turn.Place.Workspace is { } workspace && turn.Place.ShownSpace is { } space
                && turn.Place.ShownTab is { } tab && space.SplitCandidate(tab.Id) is { } candidate) {
                turn.TryCommit(new JoinSplit(workspace.WorkspaceId, window.Id, space.Id, candidate, tab.Id, Index: null), announces: false);
            }
        });

    // ⌃⌘←/→ is the one arrow pair left free: ⌥⌘←/→ switch Spaces and ⌥⌘↑/↓ tabs.
    // Splitting a single card stays menu-only because ⌘⇧+ collides with
    // zoom and ⌘W already closes the focused card. On Windows the same keys
    // move between virtual desktops, so the cards there wait for keys a
    // person chooses.
    public static readonly BrowserCommand FocusNextSplitCard = new(Kinds.FocusNextSplitCard, name: "focusNextSplitCard",
        CommandSection.SplitView, title: "Focus Next Split Card", symbol: "rectangle.trailinghalf.filled",
        shortcuts: ElseOnWindows(Special(ShortcutSpecialKey.RightArrow, Control | Command), windows: null),
        searchTerms: "split view cards focus cycle left right arrow",
        needs: [CommandNeed.Split], whenPageUsesKeys: ShortcutPreference.UseBoth, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => ShownSplit.Of(turn.Place)?.Focus(AdjacentDirection.Next, turn));

    public static readonly BrowserCommand FocusPreviousSplitCard = new(Kinds.FocusPreviousSplitCard,
        name: "focusPreviousSplitCard", CommandSection.SplitView, title: "Focus Previous Split Card",
        symbol: "rectangle.leadinghalf.filled",
        shortcuts: ElseOnWindows(Special(ShortcutSpecialKey.LeftArrow, Control | Command), windows: null),
        searchTerms: "split view cards focus cycle left right arrow",
        needs: [CommandNeed.Split], whenPageUsesKeys: ShortcutPreference.UseBoth, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => ShownSplit.Of(turn.Place)?.Focus(AdjacentDirection.Previous, turn));

    // A fixed-direction arrow, not a mirroring backward or forward one: the
    // command names a side of the screen, and it still names that side in a
    // right-to-left layout. ⇧⌘←/→ shadows extend-selection only while a split
    // is on screen; the menu items carrying it are disabled otherwise. Which
    // way a card can move depends on the layout's direction, which the shell
    // passes in `CommandContext.LayoutDirection`.
    public static readonly BrowserCommand MoveSplitCardLeft = new(Kinds.MoveSplitCardLeft, name: "moveSplitCardLeft",
        CommandSection.SplitView, title: "Move Split Card Left", symbol: "arrow.left.square",
        shortcuts: Everywhere(Special(ShortcutSpecialKey.LeftArrow, Command | Shift)),
        searchTerms: "split view cards move reorder rearrange left right arrow",
        needs: [CommandNeed.Split, CommandNeed.SplitRoomLeft], namesSide: true, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => ShownSplit.Of(turn.Place)?.Move(turn.Place.LayoutDirection.LeftOffset, turn));

    public static readonly BrowserCommand MoveSplitCardRight = new(Kinds.MoveSplitCardRight, name: "moveSplitCardRight",
        CommandSection.SplitView, title: "Move Split Card Right", symbol: "arrow.right.square",
        shortcuts: Everywhere(Special(ShortcutSpecialKey.RightArrow, Command | Shift)),
        searchTerms: "split view cards move reorder rearrange left right arrow",
        needs: [CommandNeed.Split, CommandNeed.SplitRoomRight], namesSide: true, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => ShownSplit.Of(turn.Place)?.Move(turn.Place.LayoutDirection.RightOffset, turn));

    public static readonly BrowserCommand RemoveTabFromSplit = new(Kinds.RemoveTabFromSplit, name: "removeTabFromSplit",
        CommandSection.SplitView, title: "Remove Tab From Split", symbol: "minus.rectangle",
        searchTerms: "split view card remove leave unsplit",
        needs: [CommandNeed.Split],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.ShownSpace is { } space && turn.Place.ShownTab is { } tab)
                turn.TryCommit(new LeaveSplit(turn.Place.WorkspaceId, space.Id, tab.Id), announces: false);
        });

    public static readonly BrowserCommand SeparateSplitTabs = new(Kinds.SeparateSplitTabs, name: "separateSplitTabs",
        CommandSection.SplitView, title: "Separate All Tabs", symbol: "rectangle.split.2x1.slash",
        shortcuts: ElseOnWindows(Character("u", Command | Option), windows: null),
        searchTerms: "split view break up unsplit separate cards",
        needs: [CommandNeed.Split], whenPageUsesKeys: ShortcutPreference.UseBoth,
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.ShownSpace is { } space && turn.Place.ShownTab is { SplitGroupId: { } groupId })
                turn.TryCommit(new DissolveSplit(turn.Place.WorkspaceId, space.Id, groupId), announces: false);
        });

    #endregion

}
